//
//  MulleGraphicsCanvas.h
//  MulleGraphicsCanvas
//
//  Copyright (c) 2026 Nat! - Mulle kybernetiK.
//  All rights reserved.
//
//
//  Redistribution and use in source and binary forms, with or without
//  modification, are permitted provided that the following conditions are met:
//
//  Redistributions of source code must retain the above copyright notice, this
//  list of conditions and the following disclaimer.
//
//  Redistributions in binary form must reproduce the above copyright notice,
//  this list of conditions and the following disclaimer in the documentation
//  and/or other materials provided with the distribution.
//
//  Neither the name of Mulle kybernetiK nor the names of its contributors
//  may be used to endorse or promote products derived from this software
//  without specific prior written permission.
//
//  THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS"
//  AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE
//  IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE
//  ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE
//  LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR
//  CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF
//  SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS
//  INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN
//  CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE)
//  ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE
//  POSSIBILITY OF SUCH DAMAGE.
//
#import "import.h"

#import "MulleGraphicsCanvasPaint.h"
#import "MulleGraphicsCanvasPath.h"

#import <MulleCG/CGContext.h>
#import <MulleCG/CGContext+ImageEffect.h>
#import <MulleCG/CGFramebuffer.h>


@class MulleGraphicsCanvasRegistry;


//
// A native Canvas 2D surface. It owns no pixels itself: it forwards drawing
// to the CGContext it was made for, and keeps the state Canvas needs on top of
// that context (canvas size, background colour, layers and the scratch image
// used by putImageData).
//
// Design note: this is a Canvas facade, not a CGContext subclass. CGContext is
// the rendering and resource backend. MulleGraphicsCanvas adds Canvas-specific
// state and JS-facing semantics (default path, text state, layer/registry
// bookkeeping, putImageData scratch state) and forwards drawing to a context it
// does not own. Subclassing CGContext would mix those two lifetimes and couple
// the facade to one backend implementation.
//
// The JS bridge is intentionally not visible here. MulleGraphicsCanvasJS only
// reads JavaScript arguments and calls these methods.
//
@interface MulleGraphicsCanvas : NSObject
{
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
}

+ (instancetype) canvasWithContext:(CGContext *) context
                             width:(CGFloat) width
                            height:(CGFloat) height;

- (instancetype) initWithContext:(CGContext *) context
                           width:(CGFloat) width
                          height:(CGFloat) height;

- (CGContext *) context;
- (CGAffineTransform) currentTransform;

- (CGFloat) width;
- (CGFloat) height;
- (void) setCanvasWidth:(CGFloat) width
                height:(CGFloat) height;

- (CGColor) backgroundColor;
- (void) setBackgroundColor:(CGColor) color;

//
// Settings
//
- (void) save;
- (void) restore;
- (void) reset;
- (void) resetTransform;
- (void) setTransformA:(CGFloat) a
                     b:(CGFloat) b
                     c:(CGFloat) c
                     d:(CGFloat) d
                     e:(CGFloat) e
                     f:(CGFloat) f;
- (void) transformA:(CGFloat) a
                  b:(CGFloat) b
                  c:(CGFloat) c
                  d:(CGFloat) d
                  e:(CGFloat) e
                  f:(CGFloat) f;
- (void) rotate:(CGFloat) angle;
- (void) skewX:(CGFloat) angle;
- (void) skewY:(CGFloat) angle;
- (void) scaleX:(CGFloat) x
              y:(CGFloat) y;
- (void) translateX:(CGFloat) x
                  y:(CGFloat) y;

//
// Path and drawing
//
- (void) beginPath;
- (void) closePath;
- (void) moveToX:(CGFloat) x
               y:(CGFloat) y;
- (void) lineToX:(CGFloat) x
               y:(CGFloat) y;
- (void) quadraticCurveToCX:(CGFloat) cx
                        cY:(CGFloat) cy
                         x:(CGFloat) x
                         y:(CGFloat) y;
- (void) bezierCurveToC1X:(CGFloat) c1x
                     c1Y:(CGFloat) c1y
                     c2X:(CGFloat) c2x
                     c2Y:(CGFloat) c2y
                       x:(CGFloat) x
                       y:(CGFloat) y;
- (void) arcX:(CGFloat) x
            y:(CGFloat) y
       radius:(CGFloat) radius
   startAngle:(CGFloat) startAngle
     endAngle:(CGFloat) endAngle
counterClockwise:(BOOL) counterClockwise;
- (void) arcToX1:(CGFloat) x1
              y1:(CGFloat) y1
              x2:(CGFloat) x2
              y2:(CGFloat) y2
          radius:(CGFloat) radius;
- (void) rect:(CGRect) rect;
- (void) roundRect:(CGRect) rect
            radius:(CGFloat) radius;
- (void) roundRectVarying:(CGRect) rect
             topLeft:(CGFloat) topLeft
            topRight:(CGFloat) topRight
         bottomRight:(CGFloat) bottomRight
          bottomLeft:(CGFloat) bottomLeft;
- (void) circleX:(CGFloat) x
               y:(CGFloat) y
          radius:(CGFloat) radius;
- (void) ellipseX:(CGFloat) x
                y:(CGFloat) y
              rx:(CGFloat) rx
              ry:(CGFloat) ry;
- (void) ellipseX:(CGFloat) x
                y:(CGFloat) y
              rx:(CGFloat) rx
              ry:(CGFloat) ry
         rotation:(CGFloat) rotation
       startAngle:(CGFloat) startAngle
         endAngle:(CGFloat) endAngle
 counterClockwise:(BOOL) counterClockwise;
- (void) fill;
- (void) stroke;
- (MulleGraphicsCanvasPath *) currentPath;
- (void) fillPath:(MulleGraphicsCanvasPath *) path;
- (void) strokePath:(MulleGraphicsCanvasPath *) path;
- (BOOL) isPointInPath:(MulleGraphicsCanvasPath *) path
                     x:(CGFloat) x
                     y:(CGFloat) y;
- (BOOL) isPointInStroke:(MulleGraphicsCanvasPath *) path
                       x:(CGFloat) x
                       y:(CGFloat) y;

//
// Rectangles
//
- (void) clearRect:(CGRect) rect;
- (void) fillRect:(CGRect) rect;
- (void) strokeRect:(CGRect) rect;

//
// Styles
//
- (void) setFillStyleUTF8String:(char *) style;
- (void) setStrokeStyleUTF8String:(char *) style;
- (void) setFillPaint:(MulleGraphicsCanvasPaint *) paint;
- (void) setStrokePaint:(MulleGraphicsCanvasPaint *) paint;

- (void) setGlobalAlpha:(CGFloat) alpha;
- (void) setGlobalCompositeOperationUTF8String:(char *) operation;
- (void) setLineCapUTF8String:(char *) cap;
- (void) setLineJoinUTF8String:(char *) join;
- (void) setLineWidth:(CGFloat) width;
- (void) setMiterLimit:(CGFloat) limit;
- (void) setFontUTF8String:(char *) font;
- (void) setTextAlignUTF8String:(char *) align;
- (void) setTextBaselineUTF8String:(char *) baseline;

//
// cg* globals
//
- (void) setFillColor:(CGColor) color;
- (void) setStrokeColor:(CGColor) color;
- (void) setTextColor:(CGColor) textColor
      backgroundColor:(CGColor) backgroundColor;
- (void) setFontFaceUTF8String:(char *) name;
- (void) setFontFaceId:(NSInteger) fontId;
- (void) setFontSize:(CGFloat) size;
- (void) setFontBlur:(CGFloat) blur;
- (void) setTextLetterSpacing:(CGFloat) spacing;
- (void) setTextLineHeight:(CGFloat) height;
- (void) setTextAlignmentValue:(NSInteger) alignment;
- (void) setLineCapValue:(NSInteger) cap;
- (void) setPathWindingValue:(NSInteger) winding;
- (void) setGlobalCompositeOperationValue:(NSInteger) operation;
- (void) setGlobalCompositeBlendFunc:(NSUInteger) sfactor
                              dfactor:(NSUInteger) dfactor;
- (void) setGlobalCompositeBlendFuncSeparate:(NSUInteger) srcRGB
                                      dstRGB:(NSUInteger) dstRGB
                                    srcAlpha:(NSUInteger) srcAlpha
                                    dstAlpha:(NSUInteger) dstAlpha;
- (void) setShapeAntiAlias:(BOOL) flag;
- (void) setBezierTessellation:(NSInteger) mode;

//
// Text
//
- (void) fillTextUTF8String:(char *) text
                          x:(CGFloat) x
                          y:(CGFloat) y;
- (void) textUTF8String:(char *) text
                      x:(CGFloat) x
                      y:(CGFloat) y;
- (void) textBoxUTF8String:(char *) text
                         x:(CGFloat) x
                         y:(CGFloat) y
                     width:(CGFloat) width;
- (CGRect) textBoundsForUTF8String:(char *) text;

//
// Images and patterns
//
- (void) drawImageTexture:(CGTextureID) texture
              imageWidth:(CGFloat) imageWidth
             imageHeight:(CGFloat) imageHeight
               sourceRect:(CGRect) sourceRect
          destinationRect:(CGRect) destinationRect;
- (MulleGraphicsCanvasPaint *) createPatternWithImage:(CGImage *) image
                                            repetition:(char *) repetition;

//
// Pixel access
//
- (struct CGBitmap) imageDataForRect:(CGPixelRect) rect;
- (void) putImageDataBytes:(unsigned char *) bytes
                     width:(int) width
                    height:(int) height
                         x:(int) x
                         y:(int) y
                    dirtyX:(int) dirtyX
                    dirtyY:(int) dirtyY
                dirtyWidth:(int) dirtyWidth
               dirtyHeight:(int) dirtyHeight;

//
// Layers, targets and shaders (Canvas extensions)
//
- (CGFramebuffer *) createLayerWithWidth:(CGFloat) width
                                 height:(CGFloat) height;
- (BOOL) setTarget:(CGFramebuffer *) framebuffer;
- (CGFramebuffer *) applyShaderToLayer:(CGFramebuffer *) layer
                        fragmentSource:(char *) fragmentSource
                              uniforms:(struct CGUniform *) uniforms
                                 count:(NSUInteger) count
                                target:(CGFramebuffer *) target;
- (void) setupForEffectRender;
- (void) compositeImage:(CGFramebuffer *) image
                   rect:(CGRect) rect;
- (void) scissor:(CGRect) rect;
- (void) intersectScissor:(CGRect) rect;
- (void) resetScissor;
// Clips subsequent drawing to the current path. Unlike a scissor, the clip can
// be any shape. The edge is anti aliased while shape anti aliasing is on (the
// default), and hard and stair stepped after setShapeAntiAlias:NO. The setting
// belongs to the saved state, so a save/clip/restore does not leak it.
- (void) clip;
// Clips to a path that is not the current path. The current path survives.
- (void) clipPath:(MulleGraphicsCanvasPath *) path;
- (void) resetClip;

@end
