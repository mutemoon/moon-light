"""Cross-platform nvcc builder for gpu/moongpu.cu -> moongpu.dll (Windows) / libmoongpu.so (Linux/Colab)."""

from __future__ import annotations

import ctypes
import os
import shutil
import subprocess
import sys
from pathlib import Path

_ROOT = Path(__file__).resolve().parents[2]
_GPU_DIR = _ROOT / "gpu"


def lib_path() -> Path:
    name = "moongpu.dll" if os.name == "nt" else "libmoongpu.so"
    return _GPU_DIR / name


def detect_sm() -> str:
    env_arch = os.environ.get("MOONGPU_ARCH")
    if env_arch:
        return env_arch
    try:
        out = subprocess.check_output(
            ["nvidia-smi", "--query-gpu=compute_cap", "--format=csv,noheader"],
            stderr=subprocess.DEVNULL,
            text=True,
        ).strip()
        if out:
            cap = out.splitlines()[0].strip().replace(".", "")
            if cap.isdigit():
                return f"sm_{cap}"
    except Exception:
        pass
    return "sm_61"


def _find_vcvars() -> str | None:
    if os.name != "nt" or shutil.which("cl"):
        return None
    candidates = [
        r"C:\Program Files\Microsoft Visual Studio\2022\Community\VC\Auxiliary\Build\vcvars64.bat",
        r"C:\Program Files\Microsoft Visual Studio\2022\BuildTools\VC\Auxiliary\Build\vcvars64.bat",
        r"C:\Program Files\Microsoft Visual Studio\2022\Professional\VC\Auxiliary\Build\vcvars64.bat",
        r"C:\Program Files (x86)\Microsoft Visual Studio\2019\Community\VC\Auxiliary\Build\vcvars64.bat",
    ]
    for c in candidates:
        if os.path.exists(c):
            return c
    return None


def build_if_needed(force: bool = False, ptxas_v: bool = False) -> Path:
    out = lib_path()
    srcs = [_GPU_DIR / "moongpu.cu", _GPU_DIR / "moongpu_types.h"]
    if not force and out.exists():
        out_m = out.stat().st_mtime
        if all(s.stat().st_mtime <= out_m for s in srcs):
            return out

    nvcc = shutil.which("nvcc")
    if not nvcc:
        raise RuntimeError("nvcc not found in PATH; install CUDA toolkit (or use Colab GPU runtime)")

    sm = detect_sm()
    cu = str(_GPU_DIR / "moongpu.cu")
    out_s = str(out)
    flags = ["-O3", "--use_fast_math", f"-arch={sm}", "-shared"]
    if ptxas_v:
        flags += ["-Xptxas", "-v"]
    if os.name == "nt":
        cmd_args = [nvcc, *flags, "-allow-unsupported-compiler", "-Xcompiler", "/MD", cu, "-o", out_s]
        vcvars = _find_vcvars()
        if vcvars:
            quoted = " ".join(f'"{a}"' for a in cmd_args)
            full_cmd = f'"{vcvars}" >nul && {quoted}'
            print(f"[moongpu] compiling {cu} -> {out_s} ({sm}, MSVC vcvars64)...")
            subprocess.check_call(full_cmd, shell=True)
        else:
            print(f"[moongpu] compiling {cu} -> {out_s} ({sm})...")
            subprocess.check_call(cmd_args)
    else:
        cmd_args = [nvcc, *flags, "-Xcompiler", "-fPIC", cu, "-o", out_s]
        print(f"[moongpu] compiling {cu} -> {out_s} ({sm})...")
        subprocess.check_call(cmd_args)
    return out


def load_moongpu(force_build: bool = False) -> ctypes.CDLL:
    p = build_if_needed(force=force_build)
    lib = ctypes.CDLL(str(p))

    vp, sz, i32, u64 = ctypes.c_void_p, ctypes.c_size_t, ctypes.c_int32, ctypes.c_uint64
    f32_p, u8_p, i32_p, u64_p = (
        ctypes.POINTER(ctypes.c_float),
        ctypes.POINTER(ctypes.c_uint8),
        ctypes.POINTER(ctypes.c_int32),
        ctypes.POINTER(ctypes.c_uint64),
    )

    lib.mgpu_struct_sizes.argtypes = [ctypes.POINTER(sz), ctypes.POINTER(sz)]
    lib.mgpu_struct_sizes.restype = None

    lib.mgpu_create.argtypes = [vp, sz, i32, i32, vp]
    lib.mgpu_create.restype = vp

    lib.mgpu_destroy.argtypes = [vp]
    lib.mgpu_destroy.restype = None

    lib.mgpu_reset.argtypes = [vp, u64]
    lib.mgpu_reset.restype = None

    lib.mgpu_step_device.argtypes = [vp, vp]
    lib.mgpu_step_device.restype = None

    lib.mgpu_sync.argtypes = [vp]
    lib.mgpu_sync.restype = None

    lib.mgpu_step_host.argtypes = [vp, i32_p, f32_p, u8_p, f32_p, u8_p, u8_p, f32_p]
    lib.mgpu_step_host.restype = None

    lib.mgpu_observe_only.argtypes = [vp, f32_p, u8_p]
    lib.mgpu_observe_only.restype = None

    lib.mgpu_get_device_ptrs.argtypes = [vp, vp]
    lib.mgpu_get_device_ptrs.restype = None

    lib.mgpu_import_state.argtypes = [vp, i32, vp, sz]
    lib.mgpu_import_state.restype = i32

    lib.mgpu_export_state.argtypes = [vp, i32, vp, sz]
    lib.mgpu_export_state.restype = i32

    lib.mgpu_step_ticks.argtypes = [vp, i32, i32]
    lib.mgpu_step_ticks.restype = None

    lib.mgpu_get_overflows.argtypes = [vp, u64_p, u64_p, u64_p]
    lib.mgpu_get_overflows.restype = None

    return lib


if __name__ == "__main__":
    p = build_if_needed(force=("--force" in sys.argv or "--ptxas" in sys.argv), ptxas_v=("--ptxas" in sys.argv))
    lib = load_moongpu()
    s_stat = ctypes.c_size_t()
    s_state = ctypes.c_size_t()
    lib.mgpu_struct_sizes(ctypes.byref(s_stat), ctypes.byref(s_state))
    print(f"built {p}: StaticData={s_stat.value} bytes, EnvState={s_state.value} bytes")
