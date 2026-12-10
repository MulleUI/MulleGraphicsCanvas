# MulleGraphicsCanvas Library Documentation for AI
<!-- Keywords: canvas, graphics, path, paint, gradient, rendering, objc -->

## 1. Introduction & Purpose

`MulleGraphicsCanvas` is a native Canvas 2D surface for mulle-objc. It gives an
Objective-C program the familiar HTML5 Canvas 2D drawing model (paths, fills,
strokes, rectangles, text, images, transforms, layers, shaders) without a
JavaScript host.

It solves the problem of "how do I draw simple 2D vector graphics from
Objective-C, portably, with a GPU backend and a headless path". It is a
**facade**, not a renderer: it owns no pixels. All actual rasterization is
forwarded to a `CGContext` from `MulleCG`; `MulleGraphicsCanvas` only keeps the
Canvas-specific state on top of that context (canvas size, background colour,
the current path, text/line state, the layer registry and the scratch image
used by `putImageData`).

Relationship to other libraries:

- Depends on `MulleGraphics` (specifically the `MulleCG` `CGContext` drawing
  core, `CGFramebuffer`, `CGImage`, `CGColor`, `CGPath`).
- Depends on `MulleImage` for image handling.
- Sits above the rendering backends (GL / GLES2, Cairo, ...). Some extensions
  (shaders, path clips) are backend dependent and degrade gracefully.
- The JavaScript bridge (`MulleGraphicsCanvasJS`, a separate project) only reads
  JS arguments and calls these Objective-C methods; it is intentionally not
  visible in this API.

## 2. Key Concepts & Design Philosophy

- **Facade over `CGContext`.** `MulleGraphicsCanvas` is an `NSObject`, not a
  `CGContext` subclass. Subclassing would mix the facade's lifetime with the
  backend's and couple it to one renderer. The `CGContext` is **not retained**
  by the canvas; the canvas assumes the context outlives it.
- **Per-context caching.** `+canvasWithContext:width:height:` stores exactly one
  canvas as a resource on the `CGContext`. Asking again for the same context
  returns the cached canvas and only updates its size.
- **The current path is a first class object.** Internally a
  `MulleGraphicsCanvasPath` mirrors every path builder call, so
  `-[MulleGraphicsCanvas currentPath]` returns what was built. `fill`,
  `stroke` and `clip` draw the context's current path; `fillPath:`,
  `strokePath:`, `clipPath:`, `isPointInPath:x:y:` operate on an explicit path
  and restore the current path afterwards (transactional).
- **Paints are mutable Canvas descriptors.** `MulleGraphicsCanvasPaint` is a
  mutable style object that JS mutates (add colour stops, tag a type) and later
  applies to a context for fill or stroke. It is not the immutable, shareable
  `CGPaint` value model; some variants (box gradients, direct texture image
  patterns) have no `CGPaint` equivalent.
- **Paths wrap the C `struct CGPath`.** `MulleGraphicsCanvasPath` is an
  Objective-C wrapper of the `mulle-path` float-array geometry type, giving the
  bridge a stable object lifetime while the geometry stays usable by the C
  drawing and hit-testing functions.
- **Optional GPU extensions.** Layers, shaders and arbitrary path clipping are
  Canvas extensions. They work on the nanovg GL/GLES backend and are ignored (or
  fall back) elsewhere. `setupForEffectRender` resolves its backend hook at
  runtime with `dlsym`, so a plain Canvas build does not have to link a GL
  backend.
- **State is context state.** `save`/`restore` map to `CGContextSave`/
  `CGContextRestore`; `reset` clears the context, scissor and clip, then clears
  the whole canvas.

## 3. Core API & Data Structures

### 3.1. `MulleGraphicsCanvas.h`

#### `MulleGraphicsCanvas`

The Canvas 2D surface. All drawing state lives on the backing `CGContext`.

Instance variables (public, do not touch `_`-prefixed state directly):

```objc
CGContext                      *_context;        // not retained
CGFloat                        _width;
CGFloat                        _height;
CGColor                        _backgroundColor;
MulleGraphicsCanvasRegistry    *_registry;
int                            _textAlign;
int                            _textBaseline;
CGFloat                        _lineWidth;
int                            _lineCap;
int                            _lineJoin;
CGFloat                        _miterLimit;
MulleGraphicsCanvasPath       *_path;
CGTextureID                    _putImageHandle;
int                            _putImageWidth;
int                            _putImageHeight;
```

- **Lifecycle Functions:**
  - `+ (instancetype) canvasWithContext:(CGContext *) context width:(CGFloat) width height:(CGFloat) height;`
    Preferred factory. Returns the cached canvas for `context`, creating one if
    needed; updates the size if it already exists.
  - `- (instancetype) initWithContext:(CGContext *) context width:(CGFloat) width height:(CGFloat) height;`
    Direct initializer. Sets a black background, default path and text/line
    state.
  - `- (void) dealloc` destroys the canvas; it deletes the `putImageData`
    scratch image if one was ever created.
- **Context & geometry:**
  - `- (CGContext *) context;` the backend context (not owned).
  - `- (CGAffineTransform) currentTransform;`
  - `- (CGFloat) width;` / `- (CGFloat) height;` canvas size.
  - `- (void) setCanvasWidth:(CGFloat) width height:(CGFloat) height;`
  - `- (CGColor) backgroundColor;` / `- (void) setBackgroundColor:(CGColor) color;`
  - `- (void) didAddToContext:(CGContext *) context;` / `- (void) didRemoveFromContext:(CGContext *) context;`
    hooks (no-ops by default).
- **State & transforms:**
  - `- (void) save;` / `- (void) restore;` push/pop context state.
  - `- (void) reset;` resets the context, scissor and clip, then clears the
    whole canvas.
  - `- (void) resetTransform;`
  - `- (void) setTransformA:(CGFloat) a b:(CGFloat) b c:(CGFloat) c d:(CGFloat) d e:(CGFloat) e f:(CGFloat) f;`
    resets then applies the matrix.
  - `- (void) transformA:(CGFloat) a b:(CGFloat) b c:(CGFloat) c d:(CGFloat) d e:(CGFloat) e f:(CGFloat) f;`
    concatenates the matrix.
  - `- (void) rotate:(CGFloat) angle;`
  - `- (void) skewX:(CGFloat) angle;` / `- (void) skewY:(CGFloat) angle;`
  - `- (void) scaleX:(CGFloat) x y:(CGFloat) y;`
  - `- (void) translateX:(CGFloat) x y:(CGFloat) y;`
- **Path building and drawing (current path):**
  - `- (void) beginPath;` starts a fresh current path and a fresh
    `MulleGraphicsCanvasPath`.
  - `- (void) closePath;` closes the current subpath (context and mirror path).
  - `- (void) moveToX:(CGFloat) x y:(CGFloat) y;`
  - `- (void) lineToX:(CGFloat) x y:(CGFloat) y;`
  - `- (void) quadraticCurveToCX:(CGFloat) cx cY:(CGFloat) cy x:(CGFloat) x y:(CGFloat) y;`
  - `- (void) bezierCurveToC1X:(CGFloat) c1x c1Y:(CGFloat) c1y c2X:(CGFloat) c2x c2Y:(CGFloat) c2y x:(CGFloat) x y:(CGFloat) y;`
  - `- (void) arcX:(CGFloat) x y:(CGFloat) y radius:(CGFloat) radius startAngle:(CGFloat) startAngle endAngle:(CGFloat) endAngle counterClockwise:(BOOL) counterClockwise;`
  - `- (void) arcToX1:(CGFloat) x1 y1:(CGFloat) y1 x2:(CGFloat) x2 y2:(CGFloat) y2 radius:(CGFloat) radius;`
  - `- (void) rect:(CGRect) rect;`
  - `- (void) roundRect:(CGRect) rect radius:(CGFloat) radius;`
  - `- (void) roundRectVarying:(CGRect) rect topLeft:(CGFloat) topLeft topRight:(CGFloat) topRight bottomRight:(CGFloat) bottomRight bottomLeft:(CGFloat) bottomLeft;`
  - `- (void) circleX:(CGFloat) x y:(CGFloat) y radius:(CGFloat) radius;`
  - `- (void) ellipseX:(CGFloat) x y:(CGFloat) y rx:(CGFloat) rx ry:(CGFloat) ry;`
  - `- (void) ellipseX:(CGFloat) x y:(CGFloat) y rx:(CGFloat) rx ry:(CGFloat) ry rotation:(CGFloat) rotation startAngle:(CGFloat) startAngle endAngle:(CGFloat) endAngle counterClockwise:(BOOL) counterClockwise;`
  - `- (void) fill;` fills the current path with the current fill style.
  - `- (void) stroke;` strokes the current path with the current stroke style.
  - `- (MulleGraphicsCanvasPath *) currentPath;` the current path mirror.
  - `- (void) fillPath:(MulleGraphicsCanvasPath *) path;` fills an explicit
    path; the current path is restored afterwards.
  - `- (void) strokePath:(MulleGraphicsCanvasPath *) path;` strokes an explicit
    path; the current path is restored afterwards.
  - `- (BOOL) isPointInPath:(MulleGraphicsCanvasPath *) path x:(CGFloat) x y:(CGFloat) y;`
    point-in-fill test in user space (applies the inverse current transform).
  - `- (BOOL) isPointInStroke:(MulleGraphicsCanvasPath *) path x:(CGFloat) x y:(CGFloat) y;`
    point-in-stroke test honouring line width, cap, join and miter limit.
- **Rectangles (convenience, do not touch the current path):**
  - `- (void) clearRect:(CGRect) rect;` clears to transparent (compositing
    `Copy`), then restores the current path.
  - `- (void) fillRect:(CGRect) rect;`
  - `- (void) strokeRect:(CGRect) rect;`
- **Styles:**
  - `- (void) setFillStyleUTF8String:(char *) style;` parses a CSS-ish colour
    string and sets both fill and text colour.
  - `- (void) setStrokeStyleUTF8String:(char *) style;`
  - `- (void) setFillPaint:(MulleGraphicsCanvasPaint *) paint;` applies a
    gradient/pattern paint as the fill.
  - `- (void) setStrokePaint:(MulleGraphicsCanvasPaint *) paint;`
  - `- (void) setGlobalAlpha:(CGFloat) alpha;` clamped to 0..1.
  - `- (void) setGlobalCompositeOperationUTF8String:(char *) operation;`
  - `- (void) setLineCapUTF8String:(char *) cap;`
    `"round"`, `"square"`, anything else -> `butt`.
  - `- (void) setLineJoinUTF8String:(char *) join;`
    `"round"`, `"bevel"`, anything else -> `miter`.
  - `- (void) setLineWidth:(CGFloat) width;`
  - `- (void) setMiterLimit:(CGFloat) limit;`
  - `- (void) setFontUTF8String:(char *) font;` shorthand CSS-like font
    (`"16px sans"`).
  - `- (void) setTextAlignUTF8String:(char *) align;`
    `"left"`/`"start"`, `"right"`/`"end"`, `"center"` (default).
  - `- (void) setTextBaselineUTF8String:(char *) baseline;`
    `"top"`/`"hanging"`, `"middle"` (default), `"bottom"`/`"ideographic"`,
    `"alphabetic"`.
- **cg\* globals (lower-level style setters):**
  - `- (void) setFillColor:(CGColor) color;`
  - `- (void) setStrokeColor:(CGColor) color;`
  - `- (void) setTextColor:(CGColor) textColor backgroundColor:(CGColor) backgroundColor;`
  - `- (void) setFontFaceUTF8String:(char *) name;`
  - `- (void) setFontFaceId:(NSInteger) fontId;`
  - `- (void) setFontSize:(CGFloat) size;`
  - `- (void) setFontBlur:(CGFloat) blur;`
  - `- (void) setTextLetterSpacing:(CGFloat) spacing;`
  - `- (void) setTextLineHeight:(CGFloat) height;`
  - `- (void) setTextAlignmentValue:(NSInteger) alignment;`
  - `- (void) setLineCapValue:(NSInteger) cap;`
  - `- (void) setPathWindingValue:(NSInteger) winding;` fill rule (nonzero /
    even-odd).
  - `- (void) setGlobalCompositeOperationValue:(NSInteger) operation;`
  - `- (void) setGlobalCompositeBlendFunc:(NSUInteger) sfactor dfactor:(NSUInteger) dfactor;`
  - `- (void) setGlobalCompositeBlendFuncSeparate:(NSUInteger) srcRGB dstRGB:(NSUInteger) dstRGB srcAlpha:(NSUInteger) srcAlpha dstAlpha:(NSUInteger) dstAlpha;`
  - `- (void) setShapeAntiAlias:(BOOL) flag;` also selects hard (non AA) clip
    edges for a following `clip`.
  - `- (void) setBezierTessellation:(NSInteger) mode;`
- **Text:**
  - `- (void) fillTextUTF8String:(char *) text x:(CGFloat) x y:(CGFloat) y;`
  - `- (void) textUTF8String:(char *) text x:(CGFloat) x y:(CGFloat) y;` alias
    of `fillTextUTF8String:x:y:`.
  - `- (void) textBoxUTF8String:(char *) text x:(CGFloat) x y:(CGFloat) y width:(CGFloat) width;`
    wraps a paragraph to a width.
  - `- (CGRect) textBoundsForUTF8String:(char *) text;` measured at origin 0,0.
- **Images and patterns:**
  - `- (void) drawImageTexture:(CGTextureID) texture imageWidth:(CGFloat) imageWidth imageHeight:(CGFloat) imageHeight sourceRect:(CGRect) sourceRect destinationRect:(CGRect) destinationRect;`
  - `- (MulleGraphicsCanvasPaint *) createPatternWithImage:(CGImage *) image repetition:(char *) repetition;`
    builds an image-pattern paint; aliases the texture for the requested
    repetition flags; returns `nil` on failure.
- **Pixel access:**
  - `- (struct CGBitmap) imageDataForRect:(CGPixelRect) rect;` reads back a
    rectangle as RGBA bytes; returns `CGBitmapNull` on failure (free with
    `CGBitmapDone`).
  - `- (void) putImageDataBytes:(unsigned char *) bytes width:(int) width height:(int) height x:(int) x y:(int) y dirtyX:(int) dirtyX dirtyY:(int) dirtyY dirtyWidth:(int) dirtyWidth dirtyHeight:(int) dirtyHeight;`
    uploads a pixel rectangle and blits the dirty sub-rectangle in device space
    (transform reset, alpha 1, compositing `Copy`, AA off). The scratch texture
    is cached and grown/updated across calls.
- **Layers, targets and shaders (Canvas extensions):**
  - `- (CGFramebuffer *) createLayerWithWidth:(CGFloat) width height:(CGFloat) height;`
    makes an offscreen framebuffer registered with the canvas; `nil` if
    `width`/`height` < 1.
  - `- (BOOL) setTarget:(CGFramebuffer *) framebuffer;` redirects drawing into a
    layer (`framebuffer != nil`) or back to the previous target
    (`framebuffer == nil`); also updates the canvas size to the target.
  - `- (CGFramebuffer *) applyShaderToLayer:(CGFramebuffer *) layer fragmentSource:(char *) fragmentSource uniforms:(struct CGUniform *) uniforms count:(NSUInteger) count target:(CGFramebuffer *) target;`
    renders `layer` through a fragment shader into `target` (or a new image
    when `target` is `NULL`); shader is cached by source hash.
  - `- (void) setupForEffectRender;` resolves the backend effect setup hook via
    `dlsym`.
  - `- (void) compositeImage:(CGFramebuffer *) image rect:(CGRect) rect;`
    blits a layer/image into the current target in device space.
  - `- (void) scissor:(CGRect) rect;` / `- (void) intersectScissor:(CGRect) rect;`
    / `- (void) resetScissor;` rectangular clipping.
  - `- (void) clip;` clips subsequent drawing to the current path. The edge is
    anti aliased while shape anti aliasing is on (the default) and hard after
    `setShapeAntiAlias:NO`. The setting belongs to the saved state, so a
    save/clip/restore does not leak it.
  - `- (void) clipPath:(MulleGraphicsCanvasPath *) path;` clips to an explicit
    path; the current path survives.
  - `- (void) resetClip;` removes the clip.

### 3.2. `MulleGraphicsCanvasPaint.h`

#### `struct MulleGraphicsCanvasPaintStop`

One colour stop of a gradient.

```c
struct MulleGraphicsCanvasPaintStop
{
   CGFloat   offset;
   CGColor   color;
};
```

#### `MulleGraphicsCanvasPaintType`

```c
typedef NS_ENUM( int, MulleGraphicsCanvasPaintType)
{
   MulleGraphicsCanvasPaintLinearGradient,
   MulleGraphicsCanvasPaintRadialGradient,
   MulleGraphicsCanvasPaintBoxGradient,
   MulleGraphicsCanvasPaintImagePattern
};
```

#### `MulleGraphicsCanvasPaint`

The mutable native counterpart of a Canvas gradient or pattern.

Public ivars:

```objc
int        _type;
CGPoint    _start;
CGPoint    _end;
CGRect     _rect;
CGFloat    _cornerRadius;
CGFloat    _feather;
CGFloat    _innerRadius;
CGColor    _innerColor;
CGColor    _outerColor;
struct MulleGraphicsCanvasPaintStop   *_stops;
NSUInteger _nStops;
NSUInteger _cStops;
CGTextureID _textureID;
float      _angle;
float      _alpha;
```

Properties (writable): `type`, `start`, `end`, `rect`, `cornerRadius`,
`feather`, `innerRadius`, `innerColor`, `outerColor`, `textureID`, `angle`,
`alpha` (all `assign`).

- **Lifecycle / factories:** factories, not `alloc`/`init`:
  - `+ (instancetype) linearGradientWithStart:(CGPoint) start end:(CGPoint) end;`
    starts black at 0, white at 1.
  - `+ (instancetype) radialGradientWithCenter:(CGPoint) center innerRadius:(CGFloat) innerRadius outerRadius:(CGFloat) outerRadius;`
  - `+ (instancetype) boxGradientWithRect:(CGRect) rect cornerRadius:(CGFloat) cornerRadius feather:(CGFloat) feather;`
  - `+ (instancetype) imagePatternWithImage:(CGTextureID) image rect:(CGRect) rect angle:(CGFloat) angle alpha:(CGFloat) alpha;`
- **Core operations:**
  - `- (void) addColorStop:(CGFloat) offset color:(CGColor) color;` inserts
    keeping stops sorted by offset. Coincident offsets keep insertion order
    (hard stops). The two-colour fallback (`innerColor`/`outerColor`) is kept in
    sync with the first/last stop.
  - `- (void) applyFillToContext:(CGContext *) context;` / `- (void) applyStrokeToContext:(CGContext *) context;`
    apply the paint to a context. Dispatch is by `type`. Up to 2 linear stops
    use the analytic two-colour path; more stops use a stop table.
- **Inspection:**
  - `- (NSUInteger) numberOfColorStops;`
  - `- (CGFloat) offsetOfColorStopAtIndex:(NSUInteger) index;`
  - `- (CGColor) colorOfColorStopAtIndex:(NSUInteger) index;`
    (both index accessors abort on out-of-range index).

### 3.3. `MulleGraphicsCanvasPath.h`

#### `MulleGraphicsCanvasPath`

An Objective-C wrapper around `struct CGPath` (float-array geometry).

The only ivar is `struct CGPath *_path;`. Standalone, or built from an SVG path
string.

- **Lifecycle / factories:**
  - `+ (instancetype) path;` empty path.
  - `+ (instancetype) pathWithSVGString:(char *) s;` parse an SVG path string.
  - `- (struct CGPath *) path;` the wrapped C geometry (borrowed, do not free).
- **Path building:**
  - `- (void) moveToX:(CGFloat) x y:(CGFloat) y;`
  - `- (void) lineToX:(CGFloat) x y:(CGFloat) y;`
  - `- (void) quadraticCurveToCX:(CGFloat) cx cY:(CGFloat) cy x:(CGFloat) x y:(CGFloat) y;`
  - `- (void) bezierCurveToC1X:(CGFloat) c1x c1Y:(CGFloat) c1y c2X:(CGFloat) c2x c2Y:(CGFloat) c2y x:(CGFloat) x y:(CGFloat) y;`
  - `- (void) arcToX1:(CGFloat) x1 y1:(CGFloat) y1 x2:(CGFloat) x2 y2:(CGFloat) y2 radius:(CGFloat) radius;`
  - `- (void) rect:(CGRect) rect;`
  - `- (void) roundRectVarying:(CGRect) rect topLeft:(CGFloat) topLeft topRight:(CGFloat) topRight bottomRight:(CGFloat) bottomRight bottomLeft:(CGFloat) bottomLeft;`
  - `- (void) arcX:(CGFloat) x y:(CGFloat) y radius:(CGFloat) radius startAngle:(CGFloat) startAngle endAngle:(CGFloat) endAngle counterClockwise:(BOOL) counterClockwise;`
  - `- (void) ellipseX:(CGFloat) x y:(CGFloat) y rx:(CGFloat) rx ry:(CGFloat) ry rotation:(CGFloat) rotation startAngle:(CGFloat) startAngle endAngle:(CGFloat) endAngle counterClockwise:(BOOL) counterClockwise;`
  - `- (void) closePath;`
  - `- (void) addPath:(MulleGraphicsCanvasPath *) path transform:(CGAffineTransform) transform;`
    append another path under a transform.

## 4. Performance Characteristics

- The canvas adds almost no overhead: nearly every method is a direct
  `CGContext` call, so cost is the backend's. Path building is O(1) per segment
  with an appended mirror path (a float-array).
- `+canvasWithContext:width:height:` is O(1) after the first call for a context
  (resource lookup).
- Paint colour stops are kept sorted by insertion (O(n) insert shift); applying
  a linear gradient with more than 2 stops uses a stack buffer for up to 16
  stops and heap otherwise. Radial/box gradients collapse to the first/last
  stop (two-colour) on backends that only support two colours.
- `putImageData` caches one scratch texture per canvas: same width/height
  updates in place, different size recreates the texture.
- `createPatternWithImage:repetition:` may allocate a texture alias when the
  requested repetition flags differ from the image's flags.
- Shader compilation is cached by a hash of the fragment source, so repeated
  frames with the same shader reuse the program.
- **Thread safety:** not thread-safe. There is no internal locking; a canvas
  and its `CGContext` must be used from one thread at a time. The test suite
  asserts `MulleObjCTAOKnownThreadSafeMethods` (methods may be thread safe, the
  object is not meant to be shared freely).

## 5. AI Usage Recommendations & Patterns

- **Prefer the factory.** Use `+canvasWithContext:width:height:` so a context
  keeps a single canvas of the right size. Do not create a second canvas for the
  same context by hand unless you know why.
- **Never free or retain the context from the canvas.** `_context` is not
  retained. The `CGContext` (and the drawing surface it renders into) must
  outlive the canvas.
- **`beginPath` before building a shape.** Rect helpers (`fillRect:`,
  `strokeRect:`, `clearRect:`) are self-contained and preserve the current path;
  the geometry builders (`moveToX:`, `rect:`, `arcX:`, ...) extend the current
  path.
- **`fillPath:`/`strokePath:`/`clipPath:` are transactional** on the current
  path. Use them when you want to draw or clip a stored
  `MulleGraphicsCanvasPath` without disturbing what you are currently building.
- **Do not index colour stops out of range.** `offsetOfColorStopAtIndex:` and
  `colorOfColorStopAtIndex:` abort.
- **Check for `nil`.** `createLayerWithWidth:height:`, `createPatternWithImage:repetition:`,
  `applyShaderToLayer:...` and `imageDataForRect:` all signal failure with
  `nil` / `CGBitmapNull`.
- **Free readback bitmaps.** `imageDataForRect:` returns a `struct CGBitmap`;
  call `CGBitmapDone( bitmap)` when done, and test `CGBitmapIsNull( bitmap)`
  first.
- **Extensions are backend dependent.** Layers/shaders and arbitrary path clips
  need the nanovg GL/GLES backend. On other backends these calls are ignored or
  fall back; gradient fills/strokes beyond two colours also degrade to two
  colours. Do not assume they rendered.
- **Common pitfalls:**
  - Linear gradients are the only multi-stop gradients that survive end to end;
    radial and box gradients only keep first/last stop, and gradient-filled text
    is unsupported.
  - Two path clips in a row do not intersect; the newer clip replaces the older.
  - `setShapeAntiAlias:NO` also makes a subsequent `clip` hard edged.
- **Idiomatic usage:** group state changes between `save`/`restore`, set styles
  with the `...UTF8String:` setters (they mirror the JS Canvas names), and draw
  with paths.

## 6. Integration Examples

### Example 1: Create a canvas and draw a filled shape

```objc
#import <MulleGraphicsCanvas/MulleGraphicsCanvas.h>

static void   draw_badge( CGContext *context)
{
   MulleGraphicsCanvas   *canvas;

   canvas = [MulleGraphicsCanvas canvasWithContext:context
                                             width:320.0
                                            height:240.0];

   [canvas reset];
   [canvas setFillColor:CGColorMakeWithRGBA( 0.10, 0.55, 0.90, 1.0)];
   [canvas beginPath];
   [canvas roundRect:CGRectMake( 40.0, 40.0, 240.0, 160.0)
              radius:18.0];
   [canvas fill];

   [canvas setStrokeColor:CGColorMakeWithRGBA( 1.0, 1.0, 1.0, 0.7)];
   [canvas setLineWidth:3.0];
   [canvas stroke];
}
```

### Example 2: A multi-stop linear gradient and a radial gradient

```objc
static void   draw_gradients( MulleGraphicsCanvas *canvas)
{
   MulleGraphicsCanvasPaint   *paint;

   // multi stop linear gradient, stops are sorted by offset
   paint = [MulleGraphicsCanvasPaint linearGradientWithStart:CGPointMake( 0.0, 0.0)
                                                         end:CGPointMake( 200.0, 0.0)];
   [paint addColorStop:0.0
                 color:CGColorMakeWithRGBA( 0.90, 0.20, 0.20, 1.0)];
   [paint addColorStop:0.5
                 color:CGColorMakeWithRGBA( 0.30, 0.80, 0.35, 1.0)];
   [paint addColorStop:1.0
                 color:CGColorMakeWithRGBA( 0.30, 0.35, 0.85, 1.0)];
   [canvas setFillPaint:paint];
   [canvas fillRect:CGRectMake( 20.0, 20.0, 200.0, 60.0)];

   // radial gradient, inner and outer color follow the first/last stop
   paint = [MulleGraphicsCanvasPaint radialGradientWithCenter:CGPointMake( 320.0, 50.0)
                                                 innerRadius:4.0
                                                 outerRadius:60.0];
   [paint addColorStop:0.0
                 color:CGColorMakeWithRGBA( 1.0, 0.95, 0.55, 1.0)];
   [paint addColorStop:1.0
                 color:CGColorMakeWithRGBA( 0.55, 0.05, 0.20, 1.0)];
   [canvas setFillPaint:paint];
   [canvas beginPath];
   [canvas circleX:320.0
                 y:50.0
            radius:60.0];
   [canvas fill];
}
```

### Example 3: A reusable SVG path, hit testing and path clipping

```objc
static void   draw_star( MulleGraphicsCanvas *canvas)
{
   MulleGraphicsCanvasPath    *star;
   MulleGraphicsCanvasPaint   *paint;
   BOOL                       hit;

   star = [MulleGraphicsCanvasPath pathWithSVGString:"M 0 -52 L 15 -16 L 54 -16 "
                                                     "L 23 7 L 34 48 L 0 26 L -34 48 "
                                                     "L -23 7 L -54 -16 L -15 -16 Z"];

   // fill the stored path, the current path is not disturbed
   paint = [MulleGraphicsCanvasPaint linearGradientWithStart:CGPointMake( 100.0, 100.0)
                                                         end:CGPointMake( 250.0, 250.0)];
   [paint addColorStop:0.0
                 color:CGColorMakeWithRGBA( 1.0, 0.78, 0.15, 1.0)];
   [paint addColorStop:1.0
                 color:CGColorMakeWithRGBA( 1.0, 0.18, 0.18, 1.0)];
   [canvas save];
   [canvas translateX:175.0
                   y:175.0];
   [canvas setFillPaint:paint];
   [canvas fillPath:star];
   [canvas restore];

   hit = [canvas isPointInPath:star
                            x:175.0
                            y:175.0];
   (void) hit;

   // clip subsequent drawing to the star shape
   [canvas save];
   [canvas clipPath:star];
   [canvas setFillColor:CGColorMakeWithRGBA( 0.2, 0.6, 1.0, 1.0)];
   [canvas fillRect:CGRectMake( 0.0, 0.0, 350.0, 350.0)];
   [canvas restore];
}
```

### Example 4: An offscreen layer with a shader

```objc
static void   draw_layer( MulleGraphicsCanvas *canvas, char *shader)
{
   CGFramebuffer   *layer;
   CGFramebuffer   *filtered;

   layer = [canvas createLayerWithWidth:160.0
                                 height:110.0];
   if( ! layer)
      return;

   // draw into the offscreen layer
   [canvas setTarget:layer];
   [canvas setFillColor:CGColorMakeWithRGBA( 0.10, 0.40, 0.90, 1.0)];
   [canvas fillRect:CGRectMake( 0.0, 0.0, 160.0, 110.0)];
   [canvas setTarget:nil];

   // composite the source and a shader filtered copy side by side
   [canvas compositeImage:layer
                     rect:CGRectMake( 18.0, 44.0, 160.0, 110.0)];

   filtered = [canvas applyShaderToLayer:layer
                          fragmentSource:shader
                                uniforms:NULL
                                   count:0
                                  target:NULL];
   if( filtered)
      [canvas compositeImage:filtered
                        rect:CGRectMake( 222.0, 44.0, 160.0, 110.0)];
}
```

## 7. Dependencies

Direct `mulle-sde` dependencies (from `.mulle/etc/sourcetree/config`):

- `MulleGraphics` — provides the `MulleCG` drawing core, `CGContext`,
  `CGFramebuffer`, `CGImage`, `CGColor`, `CGPath` and the paint/gradient entry
  points used by the canvas.
- `MulleImage` — image handling used for patterns and image data.
- `mulle-objc-tools` — build/tooling dependency (not linked into the library;
  marked `no-link,no-header`).

The canvas plugin-style facades also rely on `MulleObjC` (the runtime and
Foundation base classes) transitively through `MulleGraphics`.
