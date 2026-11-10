//
//  MulleGraphicsCanvasPath.m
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
#import "MulleGraphicsCanvasPath.h"

#import "import-private.h"

#import <MulleImage/UISVGImage.h>
#import <MulleImage/nanosvg.h>
#import <mulle-fparray/mulle-floatarray.h>
#import <mulle-path/CGPath.h>


static CGFloat   s_kappa = 0.5522847498307936;


static CGFloat   clamp_radius( CGFloat radius, CGFloat limit)
{
   if( radius < 0.0)
      return( 0.0);
   if( radius > limit)
      return( limit);
   return( radius);
}


static void   add_rounded_rect( struct CGPath *path,
                                CGRect rect,
                                CGFloat topLeft,
                                CGFloat topRight,
                                CGFloat bottomRight,
                                CGFloat bottomLeft)
{
   CGFloat   halfHeight;
   CGFloat   halfWidth;
   CGFloat   x0;
   CGFloat   x1;
   CGFloat   y0;
   CGFloat   y1;

   x0 = rect.origin.x;
   y0 = rect.origin.y;
   x1 = x0 + rect.size.width;
   y1 = y0 + rect.size.height;

   halfWidth  = rect.size.width / 2.0;
   halfHeight = rect.size.height / 2.0;

   topLeft     = clamp_radius( topLeft, halfWidth < halfHeight ? halfWidth : halfHeight);
   topRight    = clamp_radius( topRight, halfWidth < halfHeight ? halfWidth : halfHeight);
   bottomRight = clamp_radius( bottomRight, halfWidth < halfHeight ? halfWidth : halfHeight);
   bottomLeft  = clamp_radius( bottomLeft, halfWidth < halfHeight ? halfWidth : halfHeight);

   CGPathMoveToPoint( path, CGPointMake( x0 + topLeft, y0));

   CGPathAddLineToPoint( path, CGPointMake( x1 - topRight, y0));
   if( topRight > 0.0)
      CGPathAddCurveToPoint( path,
                             CGPointMake( x1 - topRight + s_kappa * topRight, y0),
                             CGPointMake( x1, y0 + topRight - s_kappa * topRight),
                             CGPointMake( x1, y0 + topRight));
   else
      CGPathAddLineToPoint( path, CGPointMake( x1, y0));

   CGPathAddLineToPoint( path, CGPointMake( x1, y1 - bottomRight));
   if( bottomRight > 0.0)
      CGPathAddCurveToPoint( path,
                             CGPointMake( x1, y1 - bottomRight + s_kappa * bottomRight),
                             CGPointMake( x1 - bottomRight + s_kappa * bottomRight, y1),
                             CGPointMake( x1 - bottomRight, y1));
   else
      CGPathAddLineToPoint( path, CGPointMake( x1, y1));

   CGPathAddLineToPoint( path, CGPointMake( x0 + bottomLeft, y1));
   if( bottomLeft > 0.0)
      CGPathAddCurveToPoint( path,
                             CGPointMake( x0 + bottomLeft - s_kappa * bottomLeft, y1),
                             CGPointMake( x0, y1 - bottomLeft + s_kappa * bottomLeft),
                             CGPointMake( x0, y1 - bottomLeft));
   else
      CGPathAddLineToPoint( path, CGPointMake( x0, y1));

   CGPathAddLineToPoint( path, CGPointMake( x0, y0 + topLeft));
   if( topLeft > 0.0)
      CGPathAddCurveToPoint( path,
                             CGPointMake( x0, y0 + topLeft - s_kappa * topLeft),
                             CGPointMake( x0 + topLeft - s_kappa * topLeft, y0),
                             CGPointMake( x0 + topLeft, y0));
   else
      CGPathAddLineToPoint( path, CGPointMake( x0, y0));

   CGPathCloseSubpath( path);
}


static void   add_nsvg_path( struct CGPath *path, NSVGpath *nsvgPath)
{
   float   *p;
   int     i;

   if( ! nsvgPath || nsvgPath->npts < 1)
      return;

   CGPathMoveToPoint( path, CGPointMake( nsvgPath->pts[ 0], nsvgPath->pts[ 1]));
   for( i = 0; i < nsvgPath->npts - 1; i += 3)
   {
      p = &nsvgPath->pts[ i * 2];
      CGPathAddCurveToPoint( path,
                             CGPointMake( p[ 2], p[ 3]),
                             CGPointMake( p[ 4], p[ 5]),
                             CGPointMake( p[ 6], p[ 7]));
   }

   if( nsvgPath->closed)
      CGPathCloseSubpath( path);
}


@implementation MulleGraphicsCanvasPath

+ (instancetype) path
{
   return( [self instance]);
}


//
// Canvas accepts SVG path data, not an SVG document. Wrap the data into the
// smallest document nanosvg can parse, then copy the resulting subpaths.
//
+ (instancetype) pathWithSVGString:(char *) s
{
   MulleGraphicsCanvasPath   *path;
   NSVGimage                 *image;
   NSVGpath                  *nsvgPath;
   NSVGshape                 *shape;
   UISVGImage                *svgImage;
   char                      *xml;

   if( ! s || ! *s)
      return( nil);

   xml = NULL;
   if( mulle_allocator_asprintf( &mulle_allocator_stdlib,
                                 &xml,
                                 "<svg width='1000000' height='1000000' "
                                 "viewBox='0 0 1000000 1000000'>"
                                 "<path d='%s'/></svg>",
                                 s) < 0)
      return( nil);

   svgImage = [UISVGImage newWithFileCData:mulle_data_make( xml, strlen( xml))
                             sharingObject:nil
                                 allocator:&mulle_allocator_stdlib];
   if( ! svgImage)
      return( nil);

   path  = [self path];
   image = [svgImage NSVGImage];
   if( path && image)
   {
      for( shape = image->shapes; shape; shape = shape->next)
      {
         if( ! (shape->flags & NSVG_FLAGS_VISIBLE))
            continue;

         for( nsvgPath = shape->paths; nsvgPath; nsvgPath = nsvgPath->next)
            add_nsvg_path( [path path], nsvgPath);
      }
   }

   [svgImage release];
   return( path);
}


- (instancetype) init
{
   self = [super init];
   if( self)
   {
      _path = CGPathCreate( NULL);
      if( ! _path)
      {
         [self release];
         return( nil);
      }
   }
   return( self);
}


- (void) dealloc
{
   CGPathDestroy( _path);
   [super dealloc];
}


- (struct CGPath *) path
{
   return( _path);
}


- (void) moveToX:(CGFloat) x
               y:(CGFloat) y
{
   CGPathMoveToPoint( _path, CGPointMake( x, y));
}


- (void) lineToX:(CGFloat) x
               y:(CGFloat) y
{
   CGPathAddLineToPoint( _path, CGPointMake( x, y));
}


- (void) quadraticCurveToCX:(CGFloat) cx
                        cY:(CGFloat) cy
                         x:(CGFloat) x
                         y:(CGFloat) y
{
   CGPathAddQuadToPoint( _path, CGPointMake( cx, cy), CGPointMake( x, y));
}


- (void) bezierCurveToC1X:(CGFloat) c1x
                     c1Y:(CGFloat) c1y
                     c2X:(CGFloat) c2x
                     c2Y:(CGFloat) c2y
                       x:(CGFloat) x
                       y:(CGFloat) y
{
   CGPathAddCurveToPoint( _path,
                          CGPointMake( c1x, c1y),
                          CGPointMake( c2x, c2y),
                          CGPointMake( x, y));
}


- (void) arcToX1:(CGFloat) x1
              y1:(CGFloat) y1
              x2:(CGFloat) x2
              y2:(CGFloat) y2
          radius:(CGFloat) radius
{
   CGPathAddArcToPoint( _path,
                        CGPointMake( x1, y1),
                        CGPointMake( x2, y2),
                        radius);
}


- (void) rect:(CGRect) rect
{
   add_rounded_rect( _path, rect, 0.0, 0.0, 0.0, 0.0);
}


- (void) roundRectVarying:(CGRect) rect
                 topLeft:(CGFloat) topLeft
                topRight:(CGFloat) topRight
             bottomRight:(CGFloat) bottomRight
              bottomLeft:(CGFloat) bottomLeft
{
   add_rounded_rect( _path, rect, topLeft, topRight, bottomRight, bottomLeft);
}


- (void) arcX:(CGFloat) x
            y:(CGFloat) y
       radius:(CGFloat) radius
   startAngle:(CGFloat) startAngle
     endAngle:(CGFloat) endAngle
counterClockwise:(BOOL) counterClockwise
{
   CGPathAddArc( _path,
                 NULL,
                 x, y, radius,
                 startAngle, endAngle,
                 counterClockwise ? CARotationDirectionCounterClockWise
                                  : CARotationDirectionClockWise);
}


- (void) ellipseX:(CGFloat) x
                y:(CGFloat) y
               rx:(CGFloat) rx
               ry:(CGFloat) ry
         rotation:(CGFloat) rotation
       startAngle:(CGFloat) startAngle
         endAngle:(CGFloat) endAngle
 counterClockwise:(BOOL) counterClockwise
{
   CGFloat   angle;
   CGFloat   angleStep;
   CGFloat   cosRotation;
   CGFloat   sinRotation;
   CGFloat   x0;
   CGFloat   y0;
   CGFloat   x1;
   CGFloat   y1;
   int       i;
   int       n;
   double    sweep;

   sweep = endAngle - startAngle;
   if( counterClockwise)
   {
      while( sweep > 0.0)
         sweep -= 2.0 * M_PI;
   }
   else
   {
      while( sweep < 0.0)
         sweep += 2.0 * M_PI;
   }

   if( fabs( sweep) < 1e-9)
      return;

   n         = 64;
   angleStep = sweep / n;
   cosRotation = cos( rotation);
   sinRotation = sin( rotation);

   for( i = 0; i <= n; i++)
   {
      angle = startAngle + angleStep * i;
      x0    = cos( angle) * rx;
      y0    = sin( angle) * ry;

      x1 = x + x0 * cosRotation - y0 * sinRotation;
      y1 = y + x0 * sinRotation + y0 * cosRotation;

      if( i == 0)
         CGPathMoveToPoint( _path, CGPointMake( x1, y1));
      else
         CGPathAddLineToPoint( _path, CGPointMake( x1, y1));
   }

   if( fabs( sweep) >= 2.0 * M_PI - 1e-9)
      CGPathCloseSubpath( _path);
}


- (void) closePath
{
   CGPathCloseSubpath( _path);
}


- (void) addPath:(MulleGraphicsCanvasPath *) path
       transform:(CGAffineTransform) transform
{
   struct CGPath   *copy;
   float           *floats;
   unsigned int    count;
   unsigned int    i;

   if( ! path || ! [path path])
      return;

   copy = CGPathByApplyingTransform( [path path], transform, NULL);
   if( ! copy)
      return;

   count  = mulle_floatarray_get_count( &copy->_floats);
   floats = _mulle_floatarray_get_floats( &copy->_floats);
   if( count)
   {
      _mulle_floatarray_guarantee( &_path->_floats, count);
      for( i = 0; i < count; i++)
         _mulle_floatarray_add_guaranteed( &_path->_floats, floats[ i]);
      if( copy->_lastLength)
         _path->_lastLength = copy->_lastLength;
      _path->_cacheFlags = CGPathCacheNone;
   }

   CGPathDestroy( copy);
}

@end
