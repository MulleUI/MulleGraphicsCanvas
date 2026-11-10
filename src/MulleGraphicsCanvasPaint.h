//
//  MulleGraphicsCanvasPaint.h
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

@class CGContext;


struct MulleGraphicsCanvasPaintStop
{
   CGFloat   offset;
   CGColor   color;
};


typedef NS_ENUM( int, MulleGraphicsCanvasPaintType)
{
   MulleGraphicsCanvasPaintLinearGradient,
   MulleGraphicsCanvasPaintRadialGradient,
   MulleGraphicsCanvasPaintBoxGradient,
   MulleGraphicsCanvasPaintImagePattern
};


//
// The native counterpart of a Canvas gradient or pattern. It keeps the same
// fields the old JavaScript host object did, but the drawing is done here and
// not in the JS bridge.
//
// Design note: this is intentionally an NSObject, not a CGPaint subclass.
//
// CGPaint models an immutable, shareable paint value (CGGradient, CGImage,
// CGImagePaint, CGBlendedPaint) with semantic queries such as mainColor,
// isGradient and needsBounds. MulleGraphicsCanvasPaint is a mutable Canvas
// style descriptor: JavaScript creates it, mutates it with addColorStop:, tags
// it with a type, and later applies it to a CGContext for either fill or
// stroke. Some variants, such as box gradients and direct CGTextureID image
// patterns, have no CGPaint equivalent.
//
// Making it a CGPaint subclass would force it to satisfy an immutable paint
// contract and implement unrelated paint semantics. A future refactor could
// make it conform to CGPaintable, or split it into immutable CGPaint
// subclasses plus a JS-facing builder.
//
@interface MulleGraphicsCanvasPaint : NSObject
{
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
}

@property( assign) int        type;
@property( assign) CGPoint    start;
@property( assign) CGPoint    end;
@property( assign) CGRect     rect;
@property( assign) CGFloat    cornerRadius;
@property( assign) CGFloat    feather;
@property( assign) CGFloat    innerRadius;
@property( assign) CGColor    innerColor;
@property( assign) CGColor    outerColor;
@property( assign) CGTextureID textureID;
@property( assign) float      angle;
@property( assign) float      alpha;

// a Canvas gradient starts black at 0 and white at 1
+ (instancetype) linearGradientWithStart:(CGPoint) start
                                     end:(CGPoint) end;
+ (instancetype) radialGradientWithCenter:(CGPoint) center
                             innerRadius:(CGFloat) innerRadius
                             outerRadius:(CGFloat) outerRadius;
+ (instancetype) boxGradientWithRect:(CGRect) rect
                        cornerRadius:(CGFloat) cornerRadius
                             feather:(CGFloat) feather;
+ (instancetype) imagePatternWithImage:(CGTextureID) image
                                  rect:(CGRect) rect
                                 angle:(CGFloat) angle
                                 alpha:(CGFloat) alpha;

- (void) addColorStop:(CGFloat) offset
                color:(CGColor) color;

// number of color stops added so far, 0 if none
- (NSUInteger) numberOfColorStops;
- (CGFloat) offsetOfColorStopAtIndex:(NSUInteger) index;
- (CGColor) colorOfColorStopAtIndex:(NSUInteger) index;

- (void) applyFillToContext:(CGContext *) context;
- (void) applyStrokeToContext:(CGContext *) context;

@end
