import UIKit
import QuartzCore

final class MetalView: UIView {
    override class var layerClass: AnyClass { CAMetalLayer.self }
    var metalLayer: CAMetalLayer { layer as! CAMetalLayer }
}

final class GameViewController: UIViewController, UITextFieldDelegate {
    private var handle: OpaquePointer?
    private var displayLink: CADisplayLink?
    private var lastTime: CFTimeInterval = 0
    private let hiddenField = UITextField(frame: .zero)

    override func loadView() {
        let v = MetalView(frame: UIScreen.main.bounds)
        v.isMultipleTouchEnabled = true
        v.contentScaleFactor = UIScreen.main.nativeScale
        v.metalLayer.contentsScale = UIScreen.main.nativeScale
        v.metalLayer.pixelFormat = .bgra8Unorm_srgb
        v.metalLayer.framebufferOnly = true
        view = v
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        setupHiddenTextField()
        let scale = view.contentScaleFactor
        let fbW = UInt32(max(1, view.bounds.width * scale))
        let fbH = UInt32(max(1, view.bounds.height * scale))
        let layerPtr = Unmanaged.passUnretained((view as! MetalView).metalLayer).toOpaque()
        let bundlePath = Bundle.main.resourcePath ?? ""
        let cachePath = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.path ?? ""

        handle = moon_init(layerPtr, fbW, fbH, bundlePath, cachePath)
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        moon_set_text_callback(handle, selfPtr) { ctx, active in
            guard let ctx else { return }
            let vc = Unmanaged<GameViewController>.fromOpaque(ctx).takeUnretainedValue()
            DispatchQueue.main.async {
                if active { vc.hiddenField.becomeFirstResponder() } else { vc.hiddenField.resignFirstResponder() }
            }
        }
        moon_set_clipboard_callbacks(
            handle,
            selfPtr,
            { _, buf, cap in
                guard let buf, cap > 0, let str = UIPasteboard.general.string else { return 0 }
                let bytes = Array(str.utf8.prefix(cap))
                bytes.withUnsafeBytes { raw in
                    if let base = raw.baseAddress {
                        memcpy(buf, base, bytes.count)
                    }
                }
                return bytes.count
            },
            { _, cstr in
                guard let cstr else { return }
                UIPasteboard.general.string = String(cString: cstr)
            }
        )
        registerLifecycleObservers()
        applyThermalState()
        startDisplayLink()
    }

    deinit {
        displayLink?.invalidate()
        NotificationCenter.default.removeObserver(self)
        if let handle { moon_deinit(handle) }
    }

    override var prefersStatusBarHidden: Bool { true }
    override var prefersHomeIndicatorAutoHidden: Bool { true }
    override var supportedInterfaceOrientations: UIInterfaceOrientationMask { .landscape }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        syncSize()
    }

    override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        syncSize()
    }

    private func syncSize() {
        guard let handle else { return }
        let scale = view.contentScaleFactor
        let w = UInt32(max(1, view.bounds.width * scale))
        let h = UInt32(max(1, view.bounds.height * scale))
        (view as! MetalView).metalLayer.drawableSize = CGSize(width: CGFloat(w), height: CGFloat(h))
        let ins = view.safeAreaInsets
        moon_resize(handle, w, h, Float(ins.top * scale), Float(ins.left * scale), Float(ins.bottom * scale), Float(ins.right * scale))
    }

    private func startDisplayLink() {
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        if #available(iOS 15.0, *) {
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        } else {
            link.preferredFramesPerSecond = 60
        }
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    @objc private func tick(_ link: CADisplayLink) {
        guard let handle else { return }
        if lastTime == 0 { lastTime = link.timestamp }
        let dt = Float(link.timestamp - lastTime)
        lastTime = link.timestamp
        moon_frame(handle, dt)
    }

    // MARK: - Touch

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) { sendTouches(touches, phase: 0) }
    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) { sendTouches(touches, phase: 1) }
    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { sendTouches(touches, phase: 2) }
    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { sendTouches(touches, phase: 3) }

    private func sendTouches(_ touches: Set<UITouch>, phase: UInt8) {
        guard let handle else { return }
        let scale = view.contentScaleFactor
        for t in touches {
            let p = t.location(in: view)
            let tid = UInt64(bitPattern: Int64(ObjectIdentifier(t).hashValue))
            moon_touch(handle, tid, phase, Float(p.x * scale), Float(p.y * scale))
        }
    }

    // MARK: - Lifecycle & Thermal

    private func registerLifecycleObservers() {
        let nc = NotificationCenter.default
        nc.addObserver(forName: UIApplication.willResignActiveNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self, let handle = self.handle else { return }
            self.displayLink?.isPaused = true
            moon_set_lifecycle(handle, false)
        }
        nc.addObserver(forName: UIApplication.didBecomeActiveNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self, let handle = self.handle else { return }
            self.lastTime = 0
            moon_set_lifecycle(handle, true)
            self.displayLink?.isPaused = false
        }
        nc.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
            self?.applyThermalState()
        }
    }

    private func applyThermalState() {
        guard let handle else { return }
        let s = ProcessInfo.processInfo.thermalState
        let level: UInt8 = switch s {
        case .nominal: 0
        case .fair: 1
        case .serious: 2
        case .critical: 3
        @unknown default: 1
        }
        moon_set_thermal(handle, level)
        if #available(iOS 15.0, *), let link = displayLink {
            let maxFps: Float = (level >= 3) ? 30 : 60
            link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: maxFps, preferred: maxFps)
        }
    }

    // MARK: - Soft Keyboard

    private func setupHiddenTextField() {
        hiddenField.isHidden = true
        hiddenField.delegate = self
        hiddenField.returnKeyType = .done
        view.addSubview(hiddenField)
    }

    func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
        guard let handle else { return false }
        if string.isEmpty && range.length > 0 {
            moon_text_backspace(handle)
        } else {
            for scalar in string.unicodeScalars {
                moon_text_char(handle, scalar.value)
            }
        }
        return false
    }
}
