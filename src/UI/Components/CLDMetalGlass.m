// SkyTok — © 2025-2026 @nebeesny («небесный»). GNU GPL v3 with additional terms, see LICENSE. Keep this notice; credit @nebeesny if you reuse this code.
//
// The tab bar's glass, drawn with Metal (2.1.114). What the reference's glass looks like, in its own numbers:
//   • what is under the glass is blurred by a radius of 1.45 × 2.2 = 3.19 dp, which its GPU takes as a deviation of
//     0.577 × radius + 0.5 px (≈ 2 pt on a 3× screen);
//   • along the rim lies a bevel min(11 pt, a fifth of the bar) wide: a rounded edge of glass of index 1.5 that bends what is
//     under it, at 0.75 of its strength — at the very edge the picture comes from far inside (the rim looks magnified);
//   • the surface's colour (the page 7 % toward the ink) at 0x2E over it, nothing else (the lit rim is CLDBarRim's).
// Where the picture comes from (iOS lets nobody read the screen under a view):
//   • over a playing video — the frame itself, from TikTok's video engine (-[TTVideoEngine copyPixelBuffer], the same
//     frames CLDAmbient.x reads), up to 30 times a second, straight into a Metal texture (no copy on the CPU);
//   • over a page with a picture under the bar — a drawing of the page around the bar, taken again every 48–200 ms while
//     something under it scrolls (slower when drawings come out slow) and twice a second otherwise, as the reference does;
//   • otherwise nothing: the bar shows its plain glass (the caller's tint) — `live` says which.
// All of it runs on the main thread's display link and costs nothing while nothing changes: the last frame stays drawn.
#import "CLDMetalGlass.h"
#import <Metal/Metal.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreVideo/CoreVideo.h>
#import <objc/message.h>
#import "CLDSafeKV.h"
#import "CLDSettings.h"
#import "CLDLogger.h"

NSArray *CLDPlayingEngines(void);                 // CLDAmbient.x
CGRect CLDVideoDrawingRect(UIView *pv);           // CLDAmbient.x: the view that draws the frames, in pv's coordinates
BOOL CLDVideoFilled(id engine, UIView *pv);       // CLDAmbient.x: the picture is cropped to fill (no bars)

static NSString *const kCLDGlassMSL = @
"#include <metal_stdlib>\n"
"using namespace metal;\n"
"struct VOut { float4 pos [[position]]; float2 uv; };\n"
"vertex VOut cld_quad(uint vid [[vertex_id]], constant float4 &r [[buffer(0)]]) {\n"
"  VOut o; o.pos = float4((vid & 1) ? r.z : r.x, (vid & 2) ? r.w : r.y, 0.0, 1.0);\n"
"  o.uv = float2((vid & 1) ? 1.0 : 0.0, (vid & 2) ? 1.0 : 0.0); return o; }\n"
"fragment float4 cld_rgb(VOut in [[stage_in]], texture2d<float> t [[texture(0)]], sampler s [[sampler(0)]]) {\n"
"  return float4(t.sample(s, in.uv).rgb, 1.0); }\n"
// k: x = black level, y = luma scale, z = chroma scale, w = 1 for BT.709 (else BT.601)
"fragment float4 cld_yuv(VOut in [[stage_in]], texture2d<float> ty [[texture(0)]], texture2d<float> tc [[texture(1)]],\n"
"                        sampler s [[sampler(0)]], constant float4 &k [[buffer(0)]]) {\n"
"  float y = (ty.sample(s, in.uv).r - k.x) * k.y; float2 c = (tc.sample(s, in.uv).rg - 0.5) * k.z;\n"
"  float3 rgb = k.w > 0.5 ? float3(y + 1.5748 * c.y, y - 0.1873 * c.x - 0.4681 * c.y, y + 1.8556 * c.x)\n"
"                         : float3(y + 1.402 * c.y, y - 0.344136 * c.x - 0.714136 * c.y, y + 1.772 * c.x);\n"
"  return float4(saturate(rgb), 1.0); }\n"
// one direction of a gaussian blur: k.xy one texel along it, k.z the deviation in texels
"fragment float4 cld_blur(VOut in [[stage_in]], texture2d<float> t [[texture(0)]], sampler s [[sampler(0)]],\n"
"                         constant float4 &k [[buffer(0)]]) {\n"
"  float sg = max(k.z, 0.5); int r = min(int(ceil(sg * 3.0)), 24);\n"
"  float3 sum = t.sample(s, in.uv).rgb; float ws = 1.0;\n"
"  for (int i = 1; i <= r; i++) { float w = exp(-0.5 * float(i * i) / (sg * sg));\n"
"    sum += (t.sample(s, in.uv + k.xy * float(i)).rgb + t.sample(s, in.uv - k.xy * float(i)).rgb) * w; ws += 2.0 * w; }\n"
"  return float4(sum / ws, 1.0); }\n"
"struct GlassU { float2 half_size; float2 center; float radius; float thickness; float index; float intensity;\n"
"  float4 tint; float2 back_origin; float2 back_size; float scale; float pad; };\n"
"static float cld_box(float2 p, float2 hs, float r) { float2 q = abs(p) - hs + r;\n"
"  return length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r; }\n"
// A rounded rectangle of glass with a bevel `thickness` wide: inside the bevel the surface's normal tilts from facing the
// eye (inner edge) to lying flat (outer edge); the ray through it is refracted, and the picture is taken where it lands on
// a ground 8 bevels below the glass, plus the glass's own height at that point.
"fragment float4 cld_glass(VOut in [[stage_in]], constant GlassU &u [[buffer(0)]], texture2d<float> back [[texture(0)]],\n"
"                          sampler s [[sampler(0)]]) {\n"
"  float2 frag = in.pos.xy; float2 p = frag - u.center; float sd = cld_box(p, u.half_size, u.radius);\n"
"  if (sd > 1.0) return float4(0.0);\n"
"  float2 at = frag;\n"
"  if (sd < 0.0) { float t = u.thickness;\n"
"    float gx = cld_box(p + float2(1.0, 0.0), u.half_size, u.radius) - sd, gy = cld_box(p + float2(0.0, 1.0), u.half_size, u.radius) - sd;\n"
"    float tilt = max(t + sd, 0.0) / t; float up = sqrt(max(0.0, 1.0 - tilt * tilt));\n"
"    float3 n = normalize(float3(gx * tilt, gy * tilt, up));\n"
"    float3 ray = refract(float3(0.0, 0.0, -1.0), n, 1.0 / u.index);\n"
"    float height = sd < -t ? t : sqrt(max(0.0, sd * (-2.0 * t - sd)));\n"
"    at += ray.xy * ((height + 8.0 * t) / max(1e-4, -ray.z)) * u.intensity; }\n"
"  float3 c = back.sample(s, (at / u.scale + u.back_origin) / u.back_size).rgb;\n"
"  float cover = saturate(0.5 - sd);\n"
"  return float4((u.tint.rgb + c * (1.0 - u.tint.a)) * cover, cover); }\n";

typedef struct {
    float half_size[2], center[2], radius, thickness, index, intensity;
    float tint[4];
    float back_origin[2], back_size[2], scale, pad;
    float tail[2];   // Metal rounds the struct up to its float4's 16 bytes: 80 in all
} CLDGlassUniforms;
_Static_assert(sizeof(CLDGlassUniforms) == 80, "the glass uniforms are laid out as the shader's GlassU");

#pragma mark - the GPU, once

@interface CLDGlassGPU : NSObject
@property (nonatomic, strong) id<MTLDevice> device;
@property (nonatomic, strong) id<MTLCommandQueue> queue;
@property (nonatomic, strong) id<MTLRenderPipelineState> rgb, yuv, blur, glass;
@property (nonatomic, strong) id<MTLSamplerState> sampler;
@property (nonatomic) CVMetalTextureCacheRef cache;
@end
@implementation CLDGlassGPU
+ (instancetype)shared {
    static CLDGlassGPU *gpu;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        @try {
            CLDGlassGPU *g = [CLDGlassGPU new];
            g.device = MTLCreateSystemDefaultDevice();
            if (!g.device) return;
            NSError *err = nil;
            id<MTLLibrary> lib = [g.device newLibraryWithSource:kCLDGlassMSL options:[MTLCompileOptions new] error:&err];
            if (!lib) { CLDLog(@"glass: shaders not built: %@", err.localizedDescription); return; }
            id<MTLFunction> vtx = [lib newFunctionWithName:@"cld_quad"];
            id<MTLRenderPipelineState> (^make)(NSString *) = ^id<MTLRenderPipelineState>(NSString *frag) {
                MTLRenderPipelineDescriptor *d = [MTLRenderPipelineDescriptor new];
                d.vertexFunction = vtx;
                d.fragmentFunction = [lib newFunctionWithName:frag];
                d.colorAttachments[0].pixelFormat = MTLPixelFormatBGRA8Unorm;
                NSError *e = nil;
                id<MTLRenderPipelineState> ps = [g.device newRenderPipelineStateWithDescriptor:d error:&e];
                if (!ps) CLDLog(@"glass: pipeline %@ not built: %@", frag, e.localizedDescription);
                return ps;
            };
            g.rgb = make(@"cld_rgb"); g.yuv = make(@"cld_yuv"); g.blur = make(@"cld_blur"); g.glass = make(@"cld_glass");
            if (!g.rgb || !g.yuv || !g.blur || !g.glass) return;
            MTLSamplerDescriptor *sd = [MTLSamplerDescriptor new];
            sd.minFilter = sd.magFilter = MTLSamplerMinMagFilterLinear;
            sd.sAddressMode = sd.tAddressMode = MTLSamplerAddressModeClampToEdge;
            g.sampler = [g.device newSamplerStateWithDescriptor:sd];
            g.queue = [g.device newCommandQueue];
            CVMetalTextureCacheRef cache = NULL;
            if (CVMetalTextureCacheCreate(kCFAllocatorDefault, NULL, g.device, NULL, &cache) == kCVReturnSuccess) g.cache = cache;
            if (!g.queue || !g.sampler) return;
            gpu = g;
        } @catch (NSException *e) { CLDLog(@"glass: no Metal (%@)", e.reason); gpu = nil; }
    });
    return gpu;
}
@end

#pragma mark - the view

@interface CLDGlassTicker : NSObject
@property (nonatomic, weak) CLDMetalGlass *glass;
@end

@interface CLDMetalGlass ()
- (void)tick:(CADisplayLink *)link;
@end

@implementation CLDGlassTicker
- (void)tick:(CADisplayLink *)link {
    CLDMetalGlass *g = self.glass;
    if (!g) { [link invalidate]; return; }
    [g tick:link];
}
@end

@implementation CLDMetalGlass {
    CADisplayLink *_link;
    id<MTLTexture> _back, _blurA, _blurB, _snap;   // the composed picture, its blur (two passes), the page's drawing
    CGRect _blurRegion;                            // where the blurred picture lies, in the window (pt)
    CGFloat _backScale;                            // texels per pt of the pictures (half the screen's)
    // the video
    __weak id _engine;
    __weak UIView *_engineView;
    CFTimeInterval _engineCheckedAt, _videoAt, _videoSpacing;
    void *_lastBuffer;
    // the page's drawing
    CFTimeInterval _snapAt, _snapSpacing;
    void *_snapBytes;
    size_t _snapBytesSize;
    NSPointerArray *_scrolls;
    NSMutableArray<NSValue *> *_scrollOffsets;
    BOOL _wasMoving;
    CGPoint _shift, _drawnShift;                   // 2.1.117: how far what scrolls moved since its drawing (pt)
    CFTimeInterval _gatheredAt;
    int _slowSnaps;
    // what was drawn last
    CGRect _drawnRect;
    CGFloat _drawnRadius;
    UIColor *_drawnSurface;
    BOOL _fresh;                                   // a new blurred picture since the last frame
    CFTimeInterval _sourceLostAt;
    BOOL _failed;
}

+ (Class)layerClass { return CAMetalLayer.class; }
+ (BOOL)available { return [CLDGlassGPU shared] != nil; }

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        self.userInteractionEnabled = NO;
        self.opaque = NO;
        self.backgroundColor = UIColor.clearColor;
        self.hidden = YES;
        CAMetalLayer *ml = (CAMetalLayer *)self.layer;
        ml.device = [CLDGlassGPU shared].device;
        ml.pixelFormat = MTLPixelFormatBGRA8Unorm;
        ml.framebufferOnly = YES;
        ml.opaque = NO;
        _videoSpacing = 1.0 / 60;   // 2.1.117 (owner: «как слайдшоу»): every frame the screen shows
        _snapSpacing = 0.048;
        _scrolls = [NSPointerArray weakObjectsPointerArray];
        _scrollOffsets = [NSMutableArray array];
    }
    return self;
}
- (void)dealloc {
    [_link invalidate];
    if (_snapBytes) free(_snapBytes);
}

- (void)didMoveToWindow {
    [super didMoveToWindow];
    [_link invalidate];
    _link = nil;
    if (!self.window || _failed) { [self setLive:NO]; return; }
    CGFloat s = self.window.screen.scale ?: UIScreen.mainScreen.scale;
    self.layer.contentsScale = s;
    CLDGlassTicker *t = [CLDGlassTicker new];
    t.glass = self;
    _link = [CADisplayLink displayLinkWithTarget:t selector:@selector(tick:)];
    [_link addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
}

- (void)setLive:(BOOL)live {
    if (live == _live) return;
    _live = live;
    self.hidden = !live;
    if (self.onLive) self.onLive(live);
}

- (BOOL)shown {
    if (!self.window || self.superview.hidden || self.superview.alpha < 0.01) return NO;
    for (UIView *v = self.superview; v; v = v.superview) if (v.hidden || v.alpha < 0.01) return NO;
    return UIApplication.sharedApplication.applicationState == UIApplicationStateActive;
}

#pragma mark the picture under the bar

// The playing video whose picture lies under `area` (window coordinates), on the page under the bar.
- (id)engineUnder:(CGRect)area view:(UIView **)viewOut {
    UIView *page = self.page;
    UIWindow *w = self.window;
    id best = nil; UIView *bestView = nil; CGFloat bestArea = 0;
    for (id e in CLDPlayingEngines()) {
        UIView *pv = CLDSafeKV(e, @"playerView");
        if (![pv isKindOfClass:UIView.class] || pv.window != w || pv.hidden || pv.alpha < 0.01) continue;
        if (page && ![pv isDescendantOfView:page]) continue;
        BOOL covered = NO;
        for (UIView *u = pv.superview; u && u != page; u = u.superview) if (u.hidden || u.alpha < 0.01) { covered = YES; break; }
        if (covered) continue;
        CGRect dr = [pv convertRect:CLDVideoDrawingRect(pv) toView:nil];
        CGRect meet = CGRectIntersection(dr, area);
        CGFloat a = CGRectIsNull(meet) ? 0 : meet.size.width * meet.size.height;
        if (a > bestArea) { bestArea = a; best = e; bestView = pv; }
    }
    if (viewOut) *viewOut = bestView;
    return bestArea >= area.size.width * area.size.height * 0.25 ? best : nil;
}

- (id<MTLTexture>)texture:(id<MTLTexture>)old width:(NSUInteger)w height:(NSUInteger)h target:(BOOL)target {
    if (old && old.width == w && old.height == h) return old;
    MTLTextureDescriptor *d = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatBGRA8Unorm width:w height:h mipmapped:NO];
    d.usage = MTLTextureUsageShaderRead | (target ? MTLTextureUsageRenderTarget : 0);
    d.storageMode = target ? MTLStorageModePrivate : MTLStorageModeShared;
    return [[CLDGlassGPU shared].device newTextureWithDescriptor:d];
}

static void CLDQuad(id<MTLRenderCommandEncoder> enc, CGRect r, CGRect region) {
    float clip[4] = {
        (float)((r.origin.x - region.origin.x) / region.size.width * 2 - 1),
        (float)(1 - (r.origin.y - region.origin.y) / region.size.height * 2),
        (float)((CGRectGetMaxX(r) - region.origin.x) / region.size.width * 2 - 1),
        (float)(1 - (CGRectGetMaxY(r) - region.origin.y) / region.size.height * 2) };
    [enc setVertexBytes:clip length:sizeof clip atIndex:0];
    [enc drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
}

static MTLRenderPassDescriptor *CLDPass(id<MTLTexture> t, BOOL clear) {
    MTLRenderPassDescriptor *p = [MTLRenderPassDescriptor renderPassDescriptor];
    p.colorAttachments[0].texture = t;
    p.colorAttachments[0].loadAction = clear ? MTLLoadActionClear : MTLLoadActionDontCare;
    p.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, clear ? 1 : 0);
    p.colorAttachments[0].storeAction = MTLStoreActionStore;
    return p;
}

// The frame of the playing video, drawn where it lies on screen, into _back (black round it, as TikTok's feed is).
- (BOOL)composeVideo:(id)e view:(UIView *)pv region:(CGRect)region into:(id<MTLCommandBuffer> (^)(void))buffer keep:(NSMutableArray *)keep {
    CLDGlassGPU *g = [CLDGlassGPU shared];
    SEL cp = NSSelectorFromString(@"copyPixelBuffer");
    if (!g.cache || ![e respondsToSelector:cp]) return NO;
    CVPixelBufferRef pb = ((CVPixelBufferRef (*)(id, SEL))objc_msgSend)(e, cp);
    if (!pb) return NO;
    [keep addObject:(__bridge_transfer id)pb];   // released once the GPU is done with it
    if ((void *)pb == _lastBuffer && CGRectEqualToRect(region, _blurRegion)) return YES;   // the same frame: nothing new
    size_t W = CVPixelBufferGetWidth(pb), H = CVPixelBufferGetHeight(pb);
    if (W < 8 || H < 8) return NO;
    OSType fmt = CVPixelBufferGetPixelFormatType(pb);
    BOOL yuv = fmt == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange || fmt == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange;
    if (!yuv && fmt != kCVPixelFormatType_32BGRA) return NO;
    id<MTLTexture> tex[2] = { nil, nil };
    for (int plane = 0; plane < (yuv ? 2 : 1); plane++) {
        CVMetalTextureRef ref = NULL;
        size_t pw = yuv ? CVPixelBufferGetWidthOfPlane(pb, plane) : W, ph = yuv ? CVPixelBufferGetHeightOfPlane(pb, plane) : H;
        MTLPixelFormat pf = !yuv ? MTLPixelFormatBGRA8Unorm : plane == 0 ? MTLPixelFormatR8Unorm : MTLPixelFormatRG8Unorm;
        if (CVMetalTextureCacheCreateTextureFromImage(kCFAllocatorDefault, g.cache, pb, NULL, pf, pw, ph, yuv ? plane : 0, &ref) != kCVReturnSuccess || !ref)
            return NO;
        [keep addObject:(__bridge_transfer id)ref];
        tex[plane] = CVMetalTextureGetTexture(ref);
        if (!tex[plane]) return NO;
    }
    // where the picture lies: aspect-fill or aspect-fit into the view that draws it (a filled one is cut to that view)
    CGRect dr = [pv convertRect:CLDVideoDrawingRect(pv) toView:nil];
    BOOL fill = CLDVideoFilled(e, pv);
    CGFloat k = fill ? MAX(dr.size.width / W, dr.size.height / H) : MIN(dr.size.width / W, dr.size.height / H);
    CGRect full = CGRectMake(CGRectGetMidX(dr) - W * k / 2, CGRectGetMidY(dr) - H * k / 2, W * k, H * k);
    CGRect shown = CGRectIntersection(CGRectIntersection(full, dr), region);
    if (CGRectIsNull(shown) || shown.size.width < 1 || shown.size.height < 1) return NO;
    NSUInteger bw = MAX(8, (NSUInteger)ceil(region.size.width * _backScale)), bh = MAX(8, (NSUInteger)ceil(region.size.height * _backScale));
    _back = [self texture:_back width:bw height:bh target:YES];
    if (!_back) return NO;
    id<MTLRenderCommandEncoder> enc = [buffer() renderCommandEncoderWithDescriptor:CLDPass(_back, YES)];
    if (!enc) return NO;
    [enc setRenderPipelineState:yuv ? g.yuv : g.rgb];
    [enc setFragmentSamplerState:g.sampler atIndex:0];
    [enc setFragmentTexture:tex[0] atIndex:0];
    if (yuv) {
        [enc setFragmentTexture:tex[1] atIndex:1];
        BOOL full8 = fmt == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange;
        CFTypeRef m = CVBufferCopyAttachment(pb, kCVImageBufferYCbCrMatrixKey, NULL);
        BOOL is601 = m && (CFEqual(m, kCVImageBufferYCbCrMatrix_ITU_R_601_4) || CFEqual(m, kCVImageBufferYCbCrMatrix_SMPTE_240M_1995));
        if (m) CFRelease(m);
        float kk[4] = { full8 ? 0.f : 16.f / 255, full8 ? 1.f : 255.f / 219, full8 ? 1.f : 255.f / 224, is601 ? 0.f : 1.f };
        [enc setFragmentBytes:kk length:sizeof kk atIndex:0];
    }
    // the whole picture is drawn; the scissor keeps only what its view shows
    NSUInteger sx = (NSUInteger)MAX(0, floor((shown.origin.x - region.origin.x) * _backScale));
    NSUInteger sy = (NSUInteger)MAX(0, floor((shown.origin.y - region.origin.y) * _backScale));
    NSUInteger sw = MIN(bw - MIN(sx, bw), (NSUInteger)ceil(shown.size.width * _backScale) + 1);
    NSUInteger sh = MIN(bh - MIN(sy, bh), (NSUInteger)ceil(shown.size.height * _backScale) + 1);
    if (sw < 1 || sh < 1) { [enc endEncoding]; return NO; }
    [enc setScissorRect:(MTLScissorRect){ sx, sy, sw, sh }];
    CLDQuad(enc, full, region);
    [enc endEncoding];
    _lastBuffer = (void *)pb;
    return YES;
}

// A drawing of the page around the bar (all of it but videos, which draw black there), into _snap.
- (BOOL)snapshotPage:(UIView *)page region:(CGRect)region {
    if (!page.window) return NO;
    size_t bw = MAX(8, (size_t)ceil(region.size.width * _backScale)), bh = MAX(8, (size_t)ceil(region.size.height * _backScale));
    size_t row = bw * 4, need = row * bh;
    if (need > _snapBytesSize) {
        if (_snapBytes) free(_snapBytes);
        _snapBytes = calloc(1, need);
        _snapBytesSize = _snapBytes ? need : 0;
        if (!_snapBytes) return NO;
    }
    CGColorSpaceRef cs = CGColorSpaceCreateDeviceRGB();
    CGContextRef ctx = CGBitmapContextCreate(_snapBytes, bw, bh, 8, row, cs, kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
    CGColorSpaceRelease(cs);
    if (!ctx) return NO;
    // the page's own ground first (a drawing has nothing where the page draws nothing)
    UIColor *ground = page.backgroundColor ?: page.window.backgroundColor ?: UIColor.blackColor;
    CGContextSetFillColorWithColor(ctx, [ground resolvedColorWithTraitCollection:page.traitCollection].CGColor);
    CGContextFillRect(ctx, CGRectMake(0, 0, bw, bh));
    CGContextTranslateCTM(ctx, 0, bh);
    CGContextScaleCTM(ctx, _backScale, -_backScale);
    CGRect pr = [page convertRect:page.bounds toView:nil];
    UIGraphicsPushContext(ctx);
    BOOL ok = NO;
    @try { ok = [page drawViewHierarchyInRect:CGRectOffset(pr, -region.origin.x, -region.origin.y) afterScreenUpdates:NO]; }
    @catch (__unused NSException *e) { ok = NO; }
    UIGraphicsPopContext();
    CGContextRelease(ctx);
    if (!ok) return NO;
    _snap = [self texture:_snap width:bw height:bh target:NO];
    if (!_snap) return NO;
    [_snap replaceRegion:MTLRegionMake2D(0, 0, bw, bh) mipmapLevel:0 withBytes:_snapBytes bytesPerRow:row];
    return YES;
}

// What under the bar scrolls (so the drawing is taken again soon): the scroll views that reach the area.
- (void)gatherScrolls:(UIView *)page area:(CGRect)area {
    while (_scrolls.count) [_scrolls removePointerAtIndex:0];
    [_scrollOffsets removeAllObjects];
    NSMutableArray<UIView *> *q = [NSMutableArray arrayWithObject:page];
    for (NSUInteger i = 0; i < q.count && i < 600; i++) {
        UIView *v = q[i];
        if (v.hidden || v.alpha < 0.01) continue;
        CGRect f = [v convertRect:v.bounds toView:nil];
        if (i > 0 && !CGRectIntersectsRect(f, area)) continue;
        if ([v isKindOfClass:UIScrollView.class]) {
            [_scrolls addPointer:(__bridge void *)v];
            [_scrollOffsets addObject:[NSValue valueWithCGPoint:((UIScrollView *)v).contentOffset]];
        }
        [q addObjectsFromArray:v.subviews];
    }
}
- (void)noteOffsets {
    [_scrollOffsets removeAllObjects];
    for (NSUInteger i = 0; i < _scrolls.count; i++) {
        UIScrollView *s = (__bridge UIScrollView *)[_scrolls pointerAtIndex:i];
        [_scrollOffsets addObject:[NSValue valueWithCGPoint:s ? s.contentOffset : CGPointZero]];
    }
}
// 2.1.117: whether what scrolls under the bar is being moved, and how far it went since the page was drawn (pt; positive:
// the content went up, so what is under the bar now lay lower in the drawing)
- (void)scrollState:(BOOL *)moving shift:(CGPoint *)shift {
    *moving = NO; *shift = CGPointZero;
    BOOL got = NO;
    for (NSUInteger i = 0; i < _scrolls.count && i < _scrollOffsets.count; i++) {
        UIScrollView *s = (__bridge UIScrollView *)[_scrolls pointerAtIndex:i];
        if (!s.window) continue;
        if (s.isDragging || s.isDecelerating || s.isTracking) *moving = YES;
        CGPoint was = _scrollOffsets[i].CGPointValue, now = s.contentOffset;
        if (!got && (now.x != was.x || now.y != was.y)) { *shift = CGPointMake(now.x - was.x, now.y - was.y); got = YES; }
    }
}
- (BOOL)somethingMoves {
    BOOL moves = NO;
    for (NSUInteger i = 0; i < _scrolls.count && i < _scrollOffsets.count; i++) {
        UIScrollView *s = (__bridge UIScrollView *)[_scrolls pointerAtIndex:i];
        if (!s) continue;
        if (s.isDragging || s.isDecelerating || !CGPointEqualToPoint(s.contentOffset, _scrollOffsets[i].CGPointValue)) { moves = YES; break; }
    }
    return moves;
}

- (BOOL)blur:(id<MTLTexture>)src into:(id<MTLCommandBuffer>)cb scale:(CGFloat)screenScale {
    if (!src || !cb) return NO;
    CLDGlassGPU *g = [CLDGlassGPU shared];
    _blurA = [self texture:_blurA width:src.width height:src.height target:YES];
    _blurB = [self texture:_blurB width:src.width height:src.height target:YES];
    if (!_blurA || !_blurB) return NO;
    // the reference: radius 1.45 × 2.2 dp, deviation 0.57735 × radius + 0.5 px — in this picture's texels
    float sigma = (float)((0.57735 * 3.19 * screenScale + 0.5) * (_backScale / screenScale));
    id<MTLTexture> from[2] = { src, _blurA }, to[2] = { _blurA, _blurB };
    for (int pass = 0; pass < 2; pass++) {
        id<MTLRenderCommandEncoder> enc = [cb renderCommandEncoderWithDescriptor:CLDPass(to[pass], NO)];
        if (!enc) return NO;
        [enc setRenderPipelineState:g.blur];
        [enc setFragmentSamplerState:g.sampler atIndex:0];
        [enc setFragmentTexture:from[pass] atIndex:0];
        float k[4] = { pass == 0 ? 1.f / src.width : 0, pass == 1 ? 1.f / src.height : 0, sigma, 0 };
        [enc setFragmentBytes:k length:sizeof k atIndex:0];
        float clip[4] = { -1, 1, 1, -1 };
        [enc setVertexBytes:clip length:sizeof clip atIndex:0];
        [enc drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
        [enc endEncoding];
    }
    return YES;
}

#pragma mark the frame

- (void)tick:(CADisplayLink *)link {
    if (_failed) return;
    // 2.1.114: a frame is drawn only for something new (a video frame, a drawing of the page, the bar moved): no work
    // while it all stands still
    if (![self shown] || CLDPerfMode()) { if (!self.window || CLDPerfMode()) [self setLive:NO]; return; }
    CLDGlassGPU *g = [CLDGlassGPU shared];
    if (!g) { _failed = YES; [self setLive:NO]; return; }
    @try {
        [self drawAt:link.timestamp gpu:g];
    } @catch (NSException *e) {
        _failed = YES;
        CLDLog(@"glass: off after %@", e.reason);
        [self setLive:NO];
    }
}

- (void)drawAt:(CFTimeInterval)now gpu:(CLDGlassGPU *)g {
    CGFloat S = self.window.screen.scale ?: UIScreen.mainScreen.scale;
    _backScale = MAX(1, S * 0.5);
    CGRect bar = [self convertRect:self.bounds toView:nil];
    if (bar.size.width < 20 || bar.size.height < 20) return;
    // what the refraction and the blur reach outside the glass: twice the blur and 16 pt (the reference's margin)
    CGFloat margin = 3.19 * 2 + 16;
    CGRect region = CGRectIntegral(CGRectInset(bar, -margin, -margin));
    // one command buffer for the frame, made only when something is drawn; what it reads is kept until the GPU is done
    __block id<MTLCommandBuffer> cb = nil;
    NSMutableArray *keep = [NSMutableArray array];
    id<MTLCommandBuffer> (^buffer)(void) = ^id<MTLCommandBuffer> {
        if (!cb) {
            cb = [g.queue commandBuffer];
            [cb addCompletedHandler:^(__unused id<MTLCommandBuffer> done) { (void)keep; }];
        }
        return cb;
    };
    BOOL haveSource = NO, newPicture = NO;
    // 1. a playing video under the bar (looked for four times a second; its frames up to 30 a second)
    if (now - _engineCheckedAt > 0.25 || !_engine) {
        _engineCheckedAt = now;
        UIView *found = nil;
        _engine = [self engineUnder:bar view:&found];
        _engineView = found;
    }
    id e = _engine;
    UIView *pv = _engineView;
    if (e && pv.window) {
        // a video is under the bar: its frames or nothing (a drawing of the page has it black)
        if (now - _videoAt >= _videoSpacing || !CGRectEqualToRect(region, _blurRegion) || !_blurB) {
            CFTimeInterval t0 = CACurrentMediaTime();
            void *was = _lastBuffer;
            if ([self composeVideo:e view:pv region:region into:buffer keep:keep]) {
                haveSource = YES;
                if (_lastBuffer != was || !CGRectEqualToRect(region, _blurRegion) || !_blurB) {
                    newPicture = [self blur:_back into:buffer() scale:S];
                    if (newPicture) _blurRegion = region;
                    haveSource = newPicture || _blurB != nil;
                }
                _videoAt = now;
                // 2.1.117: only a copy that costs a real part of a frame (10 ms) is asked for less often (down to 20 a
                // second); the copy was ~5 ms and the bar fell to 12 frames a second
                CFTimeInterval took = CACurrentMediaTime() - t0;
                _videoSpacing = took > 0.010 ? MIN(1.0 / 20, _videoSpacing + 0.004) : MAX(1.0 / 60, _videoSpacing - 0.002);
            }
        } else haveSource = _blurB != nil && _lastBuffer != NULL;
    } else if (self.wanted && self.page.window && _slowSnaps < 3) {
        // 2. a drawing of the page, when there is something to see under the bar.
        // 2.1.117 (owner 09.12: «изображение под ним сделай под 60 фпс, а то он как слайдшоу»): a drawing of the page costs
        // the main thread 10–30 ms, and taken every 48–200 ms while a list scrolled it both stuttered the scroll and showed
        // the bar's picture in steps. Now the page is drawn only while it stands still, 160 pt taller above and below the
        // bar; while it scrolls the last drawing slides with the content every frame (by how far the scroll view moved since),
        // and is taken again only when the content has gone past what was drawn.
        _lastBuffer = NULL;
        UIView *page = self.page;
        UIWindow *win = self.window;
        CGRect snapRegion = CGRectIntegral(CGRectIntersection(CGRectInset(region, 0, -160), win.bounds));
        if (snapRegion.size.width < 20 || snapRegion.size.height < 20) snapRegion = region;
        BOOL moving = NO;
        CGPoint shift = CGPointZero;
        [self scrollState:&moving shift:&shift];
        BOOL beyond = fabs(shift.y) > 140 || fabs(shift.x) > 140;
        BOOL due = !_snap || !CGRectEqualToRect(snapRegion, _blurRegion)
                || (!moving && ((shift.x != 0 || shift.y != 0) ? now - _snapAt >= 0.15 : now - _snapAt >= 1.0))
                || (moving && beyond && now - _snapAt >= 0.25);
        if (due) {
            CFTimeInterval t0 = CACurrentMediaTime();
            if ([self snapshotPage:page region:snapRegion]) {
                CFTimeInterval took = CACurrentMediaTime() - t0;
                if (took > 0.025) { if (++_slowSnaps == 3) CLDLog(@"glass: drawings of the page too slow (%.0f ms), plain glass there", took * 1000); }
                else _slowSnaps = 0;
                _snapAt = now;
                if (!_scrolls.count || now - _gatheredAt > 2) { _gatheredAt = now; [self gatherScrolls:page area:snapRegion]; }
                else [self noteOffsets];
                shift = CGPointZero;
                newPicture = [self blur:_snap into:buffer() scale:S];
                if (newPicture) _blurRegion = snapRegion;
                haveSource = newPicture || _blurB != nil;
            }
        } else haveSource = _snap != nil && _blurB != nil;
        _shift = shift;
    }
    if (!haveSource || !_blurB) {
        if (!_sourceLostAt) _sourceLostAt = now;
        // 2.1.121 (owner: «блики пропадают»): 1.5 s (was 0.4) — a tab switch or the next video took the bent rim away for a moment
        if (now - _sourceLostAt > 1.5) [self setLive:NO];
        if (cb) [cb commit];
        return;
    }
    _sourceLostAt = 0;
    // 3. the glass itself, when anything changed
    CGRect b = self.bounds;
    CGFloat radius = MIN(self.radius > 0 ? self.radius : b.size.height / 2, b.size.height / 2);
    UIColor *surface = self.surface ?: [UIColor colorWithWhite:0.07 alpha:1];
    if (_lastBuffer) _shift = CGPointZero;   // the video's frames are taken where they are
    BOOL changed = newPicture || !CGRectEqualToRect(bar, _drawnRect) || radius != _drawnRadius || ![surface isEqual:_drawnSurface]
                || !CGPointEqualToPoint(_shift, _drawnShift);
    if (!changed && _live) { if (cb) [cb commit]; return; }
    CAMetalLayer *ml = (CAMetalLayer *)self.layer;
    CGSize ds = CGSizeMake(round(b.size.width * S), round(b.size.height * S));
    if (!CGSizeEqualToSize(ml.drawableSize, ds)) ml.drawableSize = ds;
    id<CAMetalDrawable> drawable = [ml nextDrawable];
    if (!drawable) { if (cb) [cb commit]; return; }
    MTLRenderPassDescriptor *pass = CLDPass(drawable.texture, YES);
    pass.colorAttachments[0].clearColor = MTLClearColorMake(0, 0, 0, 0);
    id<MTLRenderCommandEncoder> enc = [buffer() renderCommandEncoderWithDescriptor:pass];
    if (!enc) { [cb commit]; return; }
    CGFloat r = 0, gg = 0, bb = 0, a = 1;
    if (![surface getRed:&r green:&gg blue:&bb alpha:&a]) { CGFloat w = 0; [surface getWhite:&w alpha:&a]; r = gg = bb = w; }
    const float tintA = 0x2E / 255.f;
    CLDGlassUniforms u = {
        .half_size = { (float)(ds.width / 2), (float)(ds.height / 2) },
        .center = { (float)(ds.width / 2), (float)(ds.height / 2) },
        .radius = (float)(radius * S),
        .thickness = (float)MAX(1, MIN(11 * S, MIN(ds.width, ds.height) / 5)),
        .index = 1.5f,
        .intensity = 0.75f,
        .tint = { (float)r * tintA, (float)gg * tintA, (float)bb * tintA, tintA },
        .back_origin = { (float)(bar.origin.x - _blurRegion.origin.x + _shift.x), (float)(bar.origin.y - _blurRegion.origin.y + _shift.y) },
        .back_size = { (float)_blurRegion.size.width, (float)_blurRegion.size.height },
        .scale = (float)S,
    };
    [enc setRenderPipelineState:g.glass];
    [enc setFragmentBytes:&u length:sizeof u atIndex:0];
    [enc setFragmentTexture:_blurB atIndex:0];
    [enc setFragmentSamplerState:g.sampler atIndex:0];
    float clip[4] = { -1, 1, 1, -1 };
    [enc setVertexBytes:clip length:sizeof clip atIndex:0];
    [enc drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:4];
    [enc endEncoding];
    [cb presentDrawable:drawable];
    [cb commit];
    _drawnRect = bar; _drawnRadius = radius; _drawnSurface = surface; _drawnShift = _shift;
    if (!_live) [self setLive:YES];
}
@end
