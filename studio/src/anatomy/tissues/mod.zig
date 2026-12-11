const ansur = @import("../../core/ansur2.zig");
const sys = @import("../system.zig");
const ba = @import("../anchors.zig");
const trace_mod = @import("../trace.zig");

pub const fat = @import("fat.zig");
pub const veins = @import("veins.zig");

pub fn buildFatAndVessels(scene: *sys.AnatomyScene, atlas: *const ansur.LandmarkAtlas) !void {
    const fallback = ba.OsteoAnchors.initFallback(atlas);
    try buildFatAndVesselsAttached(scene, atlas, &fallback, null, null);
}

pub fn buildFatAndVesselsAttached(
    scene: *sys.AnatomyScene,
    atlas: *const ansur.LandmarkAtlas,
    anc: *const ba.OsteoAnchors,
    surface: ?*const ba.TissueSurfaceSnapper,
    trace: ?*trace_mod.SculptTrace,
) !void {
    try fat.build(scene, atlas, anc, surface, trace);
    try veins.build(scene, atlas, anc);
}
