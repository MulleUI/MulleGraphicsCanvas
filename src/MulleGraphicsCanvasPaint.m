//
//  MulleGraphicsCanvasPaint.m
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
#import "MulleGraphicsCanvasPaint.h"

#import "import-private.h"

#import <MulleCG/CGContext.h>
#import <MulleCG/CGContext+Drawing.h>
#import <MulleCG/CGTypes.h>


@implementation MulleGraphicsCanvasPaint

@synthesize type         = _type;
@synthesize start        = _start;
@synthesize end          = _end;
@synthesize rect         = _rect;
@synthesize cornerRadius = _cornerRadius;
@synthesize feather      = _feather;
@synthesize innerRadius  = _innerRadius;
@synthesize innerColor   = _innerColor;
@synthesize outerColor   = _outerColor;
@synthesize textureID    = _textureID;
@synthesize angle        = _angle;
@synthesize alpha        = _alpha;


+ (instancetype) linearGradientWithStart:(CGPoint) start
                                     end:(CGPoint) end
{
   MulleGraphicsCanvasPaint   *paint;

   paint = [self instance];
   [paint setType:MulleGraphicsCanvasPaintLinearGradient];
   [paint setStart:start];
   [paint setEnd:end];
   [paint setInnerColor:CGColorMakeWithHexColor( 0x000000FF)];
   [paint setOuterColor:CGColorMakeWithHexColor( 0xFFFFFFFF)];
   return( paint);
}


+ (instancetype) radialGradientWithCenter:(CGPoint) center
                             innerRadius:(CGFloat) innerRadius
                             outerRadius:(CGFloat) outerRadius
{
   MulleGraphicsCanvasPaint   *paint;

   paint = [self instance];
   [paint setType:MulleGraphicsCanvasPaintRadialGradient];
   [paint setStart:center];
   [paint setInnerRadius:innerRadius];
   [paint setFeather:outerRadius];
   [paint setInnerColor:CGColorMakeWithHexColor( 0x000000FF)];
   [paint setOuterColor:CGColorMakeWithHexColor( 0xFFFFFFFF)];
   return( paint);
}


+ (instancetype) boxGradientWithRect:(CGRect) rect
                        cornerRadius:(CGFloat) cornerRadius
                             feather:(CGFloat) feather
{
   MulleGraphicsCanvasPaint   *paint;

   paint = [self instance];
   [paint setType:MulleGraphicsCanvasPaintBoxGradient];
   [paint setRect:rect];
   [paint setCornerRadius:cornerRadius];
   [paint setFeather:feather];
   [paint setInnerColor:CGColorMakeWithHexColor( 0x000000FF)];
   [paint setOuterColor:CGColorMakeWithHexColor( 0xFFFFFFFF)];
   return( paint);
}


+ (instancetype) imagePatternWithImage:(CGTextureID) image
                                  rect:(CGRect) rect
                                 angle:(CGFloat) angle
                                 alpha:(CGFloat) alpha
{
   MulleGraphicsCanvasPaint   *paint;

   paint = [self instance];
   [paint setType:MulleGraphicsCanvasPaintImagePattern];
   [paint setTextureID:image];
   [paint setRect:rect];
   [paint setAngle:(float) angle];
   [paint setAlpha:(float) alpha];
   return( paint);
}


- (void) addColorStop:(CGFloat) offset
                color:(CGColor) color
{
   if( offset == 0.0)
      [self setInnerColor:color];
   else
      if( offset == 1.0)
         [self setOuterColor:color];
}


- (void) applyFillToContext:(CGContext *) context
{
   switch( _type)
   {
   case MulleGraphicsCanvasPaintLinearGradient :
      CGContextSetFillLinearGradient( context, _start, _end, _innerColor, _outerColor);
      break;
   case MulleGraphicsCanvasPaintRadialGradient :
      CGContextSetFillRadialGradient( context,
         CACircleMakeWithCenterAndRadius( _start, _feather),
         _outerColor, _innerRadius, _innerColor);
      break;
   case MulleGraphicsCanvasPaintBoxGradient :
      CGContextSetFillBoxGradient( context, _rect, _cornerRadius,
         _innerColor, _feather, _outerColor);
      break;
   case MulleGraphicsCanvasPaintImagePattern :
      CGContextSetFillImagePattern( context, _textureID, _rect, _angle, _alpha);
      break;
   }
}


- (void) applyStrokeToContext:(CGContext *) context
{
   switch( _type)
   {
   case MulleGraphicsCanvasPaintLinearGradient :
      CGContextSetStrokeLinearGradient( context, _start, _end, _innerColor, _outerColor);
      break;
   case MulleGraphicsCanvasPaintRadialGradient :
      CGContextSetStrokeRadialGradient( context,
         CACircleMakeWithCenterAndRadius( _start, _feather),
         _outerColor, _innerRadius, _innerColor);
      break;
   case MulleGraphicsCanvasPaintBoxGradient :
      CGContextSetStrokeBoxGradient( context, _rect, _cornerRadius,
         _innerColor, _feather, _outerColor);
      break;
   case MulleGraphicsCanvasPaintImagePattern :
      CGContextSetStrokeImagePattern( context, _textureID, _rect, _angle, _alpha);
      break;
   }
}

@end
