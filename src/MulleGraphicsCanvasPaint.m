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

#include <stdlib.h>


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


- (void) dealloc
{
   free( _stops);
   [super dealloc];
}


// Keeps the stops sorted by offset. Stops with the same offset keep their
// insertion order, which makes a later stop override an earlier one.
- (void) addColorStop:(CGFloat) offset
                color:(CGColor) color
{
   struct MulleGraphicsCanvasPaintStop   *stops;
   NSUInteger                            capacity;
   NSUInteger                            i;

   if( _nStops == _cStops)
   {
      capacity = _cStops ? _cStops * 2 : 4;
      stops    = realloc( _stops, capacity * sizeof( *stops));
      if( ! stops)
         return;
      _stops  = stops;
      _cStops = capacity;
   }

   for( i = _nStops; i > 0 && _stops[ i - 1].offset > offset; i--)
      _stops[ i] = _stops[ i - 1];

   _stops[ i].offset = offset;
   _stops[ i].color  = color;
   _nStops++;

   // keep the two color fallback in sync with the stops
   [self setInnerColor:_stops[ 0].color];
   [self setOuterColor:_stops[ _nStops - 1].color];
}


- (NSUInteger) numberOfColorStops
{
   return( _nStops);
}


- (CGFloat) offsetOfColorStopAtIndex:(NSUInteger) index
{
   if( index >= _nStops)
      abort();
   return( _stops[ index].offset);
}


- (CGColor) colorOfColorStopAtIndex:(NSUInteger) index
{
   if( index >= _nStops)
      abort();
   return( _stops[ index].color);
}


//
// Applies a linear gradient. Up to 2 stops use the analytic two color path,
// more stops are handed to the backend as a stop table.
//
static void   applyLinearGradientStops( MulleGraphicsCanvasPaint *paint,
                                        CGContext *context,
                                        BOOL stroke)
{
   CGColor      stackColors[ 16];
   CGFloat      stackLocations[ 16];
   CGColor      *colors;
   CGFloat      *locations;
   NSUInteger   count;
   NSUInteger   i;

   count = [paint numberOfColorStops];
   if( count <= 2)
   {
      if( stroke)
         CGContextSetStrokeLinearGradient( context, [paint start], [paint end],
                                           [paint innerColor], [paint outerColor]);
      else
         CGContextSetFillLinearGradient( context, [paint start], [paint end],
                                         [paint innerColor], [paint outerColor]);
      return;
   }

   if( count <= 16)
   {
      colors    = stackColors;
      locations = stackLocations;
   }
   else
   {
      colors    = malloc( count * sizeof( CGColor));
      locations = malloc( count * sizeof( CGFloat));
      if( ! colors || ! locations)
      {
         free( colors);
         free( locations);
         return;
      }
   }

   for( i = 0; i < count; i++)
   {
      colors[ i]    = [paint colorOfColorStopAtIndex:i];
      locations[ i] = [paint offsetOfColorStopAtIndex:i];
   }

   if( stroke)
      CGContextSetStrokeLinearGradientStops( context, [paint start], [paint end],
                                             colors, locations, count);
   else
      CGContextSetFillLinearGradientStops( context, [paint start], [paint end],
                                           colors, locations, count);

   if( colors != stackColors)
   {
      free( colors);
      free( locations);
   }
}


- (void) applyFillToContext:(CGContext *) context
{
   switch( _type)
   {
   case MulleGraphicsCanvasPaintLinearGradient :
      applyLinearGradientStops( self, context, NO);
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
      applyLinearGradientStops( self, context, YES);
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
