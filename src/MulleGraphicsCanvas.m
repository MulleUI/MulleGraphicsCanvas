//
//  MulleGraphicsCanvas.m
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
#define _GNU_SOURCE

#import "MulleGraphicsCanvas.h"

#import "import-private.h"

#import <MulleCG/CGContext+CGFramebuffer.h>
#import <MulleCG/CGContext+Drawing.h>
#import <MulleCG/CGContext+ImageEffect.h>
#import <MulleCG/CGContext+Render.h>
#import <MulleCG/CGContext+Shader.h>
#import <MulleCG/CGContext+UIGraphicsDrawing.h>
#import <MulleCG/CGFramebuffer.h>
#import <MulleCG/CGImage.h>
#import <mulle-path/CGPath.h>
#import <mulle-color/CGColor.h>
#import <mulle-color/CGColorNames.h>
#import <mulle-frame/CGFrame.h>

#include <dlfcn.h>
#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>


struct MulleGraphicsCanvasLayer
{
   struct MulleGraphicsCanvasLayer   *next;
   CGTextureID                       textureID;
   CGFramebuffer                     *framebuffer;
};

struct MulleGraphicsCanvasTarget
{
   struct MulleGraphicsCanvasTarget   *next;
   struct CGContextFramebuffer        framebuffer;
   struct CGFrameInfo                 frameInfo;
};

struct MulleGraphicsCanvasImageAlias
{
   struct MulleGraphicsCanvasImageAlias   *next;
   CGTextureID                            sourceTextureID;
   NSUInteger                             textureFlags;
   CGImage                               *image;
};


//
// Internal ownership helper. NSObject only because it owns Objective-C
// resources and C allocations. It is not part of the Canvas API and does not
// represent a CG resource or a drawable.
//
@interface MulleGraphicsCanvasRegistry : NSObject
{
   struct MulleGraphicsCanvasLayer       *_layers;
   struct MulleGraphicsCanvasTarget      *_targets;
   struct MulleGraphicsCanvasImageAlias  *_aliases;
}

- (void) addFramebuffer:(CGFramebuffer *) framebuffer;
- (CGFramebuffer *) framebufferForTextureID:(CGTextureID) textureID;
- (void) removeFramebufferForTextureID:(CGTextureID) textureID;
- (CGImage *) imageAliasForImage:(CGImage *) image
                    textureFlags:(NSUInteger) textureFlags
                         context:(CGContext *) context;
- (void) pushContext:(CGContext *) context framebuffer:(CGFramebuffer *) framebuffer;
- (BOOL) popContext:(CGContext *) context;

@end


@implementation MulleGraphicsCanvasRegistry

- (void) dealloc
{
   struct MulleGraphicsCanvasImageAlias  *alias;
   struct MulleGraphicsCanvasImageAlias  *nextAlias;
   struct MulleGraphicsCanvasLayer       *layer;
   struct MulleGraphicsCanvasLayer       *nextLayer;
   struct MulleGraphicsCanvasTarget      *target;
   struct MulleGraphicsCanvasTarget      *nextTarget;

   for( alias = _aliases; alias; alias = nextAlias)
   {
      nextAlias = alias->next;
      [alias->image release];
      free( alias);
   }

   for( layer = _layers; layer; layer = nextLayer)
   {
      nextLayer = layer->next;
      [layer->framebuffer release];
      free( layer);
   }

   for( target = _targets; target; target = nextTarget)
   {
      nextTarget = target->next;
      free( target);
   }

   [super dealloc];
}


- (void) addFramebuffer:(CGFramebuffer *) framebuffer
{
   struct MulleGraphicsCanvasLayer   *layer;

   layer = malloc( sizeof( struct MulleGraphicsCanvasLayer));
   if( ! layer)
      return;

   layer->textureID   = [framebuffer textureID];
   layer->framebuffer = [framebuffer retain];
   layer->next        = _layers;
   _layers            = layer;
}


- (CGFramebuffer *) framebufferForTextureID:(CGTextureID) textureID
{
   struct MulleGraphicsCanvasLayer   *layer;

   for( layer = _layers; layer; layer = layer->next)
      if( layer->textureID == textureID)
         return( layer->framebuffer);
   return( NULL);
}


- (void) removeFramebufferForTextureID:(CGTextureID) textureID
{
   struct MulleGraphicsCanvasLayer   **p;
   struct MulleGraphicsCanvasLayer   *layer;

   for( p = &_layers; *p; p = &(*p)->next)
   {
      layer = *p;
      if( layer->textureID == textureID)
      {
         *p = layer->next;
         [layer->framebuffer release];
         free( layer);
         return;
      }
   }
}


- (CGImage *) imageAliasForImage:(CGImage *) image
                    textureFlags:(NSUInteger) textureFlags
                         context:(CGContext *) context
{
   struct CGBitmap                      bitmap;
   struct MulleGraphicsCanvasImageAlias *alias;
   CGImage                              *aliased;
   CGPixelSize                           size;
   CGTextureID                           sourceTextureID;

   sourceTextureID = [image textureID];
   for( alias = _aliases; alias; alias = alias->next)
      if( alias->sourceTextureID == sourceTextureID &&
          alias->textureFlags == textureFlags)
         return( alias->image);

   bitmap = [image RGBABytesBitmap:NULL];
   if( CGBitmapIsNull( bitmap))
      return( nil);

   size    = [image bitmapSize];
   aliased = [CGImage imageWithRGBABytes:bitmap.bytes
                               bitmapSize:size
                             textureFlags:textureFlags
                                  context:context];
   CGBitmapDone( bitmap);
   if( ! aliased)
      return( nil);

   alias = malloc( sizeof( struct MulleGraphicsCanvasImageAlias));
   if( ! alias)
      return( nil);

   alias->sourceTextureID = sourceTextureID;
   alias->textureFlags    = textureFlags;
   alias->image           = [aliased retain];
   alias->next            = _aliases;
   _aliases               = alias;
   return( aliased);
}


- (void) pushContext:(CGContext *) context framebuffer:(CGFramebuffer *) framebuffer
{
   struct CGFrameInfo                frameInfo;
   struct MulleGraphicsCanvasTarget  *target;

   target = malloc( sizeof( struct MulleGraphicsCanvasTarget));
   if( ! target)
      return;

   target->framebuffer = [context currentFramebuffer];
   [context getCurrentFrameInfo:&target->frameInfo];
   target->next = _targets;
   _targets     = target;

   [context flushRender];
   [context bindFramebuffer:CGContextFramebufferMakeWithFramebuffer( framebuffer)];
   frameInfo = CGFrameInfoFBMake( [framebuffer bitmapSize], 1.0, 1.0);
   [context changeRender:&frameInfo];
}


- (BOOL) popContext:(CGContext *) context
{
   struct MulleGraphicsCanvasTarget   *target;

   target = _targets;
   if( ! target)
      return( NO);

   [context flushRender];
   [context bindFramebuffer:target->framebuffer];
   [context changeRender:&target->frameInfo];

   _targets = target->next;
   free( target);
   return( YES);
}

@end


static void   restore_context_path( CGContext *context,
                                   MulleGraphicsCanvasPath *path)
{
   CGContextBeginPath( context);
   if( path)
      CGContextAddCGPath( context, [path path]);
}


struct canvas_stroke_polyline
{
   CGPoint        *points;
   unsigned int   count;
   unsigned int   capacity;
};


static CGFloat   canvas_point_distance_squared( CGPoint a, CGPoint b)
{
   CGFloat   dx;
   CGFloat   dy;

   dx = a.x - b.x;
   dy = a.y - b.y;
   return( dx * dx + dy * dy);
}


static int   canvas_point_in_disc( CGPoint point, CGPoint center, CGFloat radius)
{
   return( canvas_point_distance_squared( point, center) <= radius * radius);
}


static int   canvas_point_in_triangle( CGPoint point,
                                       CGPoint a,
                                       CGPoint b,
                                       CGPoint c)
{
   CGFloat   d1;
   CGFloat   d2;
   CGFloat   d3;
   int       has_negative;
   int       has_positive;

   d1 = (point.x - b.x) * (a.y - b.y) - (a.x - b.x) * (point.y - b.y);
   d2 = (point.x - c.x) * (b.y - c.y) - (b.x - c.x) * (point.y - c.y);
   d3 = (point.x - a.x) * (c.y - a.y) - (c.x - a.x) * (point.y - a.y);

   has_negative = d1 < 0.0 || d2 < 0.0 || d3 < 0.0;
   has_positive = d1 > 0.0 || d2 > 0.0 || d3 > 0.0;
   return( ! (has_negative && has_positive));
}


static int   canvas_point_in_stroke_rectangle( CGPoint point,
                                               CGPoint start,
                                               CGPoint end,
                                               CGFloat halfWidth,
                                               CGFloat startExtension,
                                               CGFloat endExtension)
{
   CGFloat   along;
   CGFloat   dx;
   CGFloat   dy;
   CGFloat   length;
   CGFloat   lengthSquared;
   CGFloat   perpendicular;

   dx            = end.x - start.x;
   dy            = end.y - start.y;
   lengthSquared = dx * dx + dy * dy;
   if( lengthSquared <= 0.000001)
      return( 0);

   length        = sqrt( lengthSquared);
   along         = ((point.x - start.x) * dx + (point.y - start.y) * dy) / length;
   perpendicular = ((point.x - start.x) * -dy + (point.y - start.y) * dx) / length;
   if( perpendicular < 0.0)
      perpendicular = -perpendicular;

   return( along >= -startExtension &&
           along <= length + endExtension &&
           perpendicular <= halfWidth);
}


static int   canvas_point_in_join( CGPoint point,
                                   CGPoint previous,
                                   CGPoint vertex,
                                   CGPoint next,
                                   CGFloat halfWidth,
                                   int lineJoin,
                                   CGFloat miterLimit)
{
   CGFloat   cross;
   CGFloat   d0x;
   CGFloat   d0y;
   CGFloat   d1x;
   CGFloat   d1y;
   CGFloat   length0;
   CGFloat   length1;
   CGFloat   n0x;
   CGFloat   n0y;
   CGFloat   n1x;
   CGFloat   n1y;
   CGFloat   sumLength;
   CGFloat   sumX;
   CGFloat   sumY;
   CGPoint   a;
   CGPoint   b;
   CGPoint   tip;

   d0x = vertex.x - previous.x;
   d0y = vertex.y - previous.y;
   d1x = next.x - vertex.x;
   d1y = next.y - vertex.y;

   length0 = sqrt( d0x * d0x + d0y * d0y);
   length1 = sqrt( d1x * d1x + d1y * d1y);
   if( length0 <= 0.000001 || length1 <= 0.000001)
      return( 0);

   d0x /= length0;
   d0y /= length0;
   d1x /= length1;
   d1y /= length1;

   if( lineJoin == CGLineCapRound)
      return( canvas_point_in_disc( point, vertex, halfWidth));

   cross = d0x * d1y - d0y * d1x;
   if( fabs( cross) <= 0.000001)
      return( 0);

   n0x = -d0y;
   n0y = d0x;
   n1x = -d1y;
   n1y = d1x;
   if( cross > 0.0)
   {
      n0x = -n0x;
      n0y = -n0y;
      n1x = -n1x;
      n1y = -n1y;
   }

   a.x = vertex.x + n0x * halfWidth;
   a.y = vertex.y + n0y * halfWidth;
   b.x = vertex.x + n1x * halfWidth;
   b.y = vertex.y + n1y * halfWidth;

   if( lineJoin != CGLineCapMiter)
      return( canvas_point_in_triangle( point, vertex, a, b));

   sumX      = n0x + n1x;
   sumY      = n0y + n1y;
   sumLength = sqrt( sumX * sumX + sumY * sumY);
   if( sumLength <= 0.000001)
      return( 0);

   if( sumLength * 0.5 * miterLimit < 1.0)
      return( canvas_point_in_triangle( point, vertex, a, b));

   tip.x = vertex.x + sumX / sumLength * (2.0 * halfWidth / sumLength);
   tip.y = vertex.y + sumY / sumLength * (2.0 * halfWidth / sumLength);

   return( canvas_point_in_triangle( point, vertex, a, tip) ||
           canvas_point_in_triangle( point, vertex, tip, b));
}


static int   canvas_stroke_polyline_add( struct canvas_stroke_polyline *polyline,
                                        CGPoint point)
{
   CGPoint       *points;
   unsigned int  capacity;

   if( polyline->count == polyline->capacity)
   {
      capacity = polyline->capacity ? polyline->capacity * 2 : 32;
      points   = realloc( polyline->points, capacity * sizeof( CGPoint));
      if( ! points)
         return( 0);
      polyline->points   = points;
      polyline->capacity = capacity;
   }

   polyline->points[ polyline->count++] = point;
   return( 1);
}


static int   canvas_stroke_polyline_previous_point( struct canvas_stroke_polyline *polyline,
                                                    unsigned int index,
                                                    int closed,
                                                    CGPoint *point)
{
   unsigned int   i;
   unsigned int   j;
   unsigned int   limit;

   limit = closed ? polyline->count : index;
   for( i = 1; i <= limit; i++)
   {
      j = closed ? (index + polyline->count - i) % polyline->count : index - i;
      if( canvas_point_distance_squared( polyline->points[ j],
                                         polyline->points[ index]) > 0.000001)
      {
         *point = polyline->points[ j];
         return( 1);
      }
   }
   return( 0);
}


static int   canvas_stroke_polyline_next_point( struct canvas_stroke_polyline *polyline,
                                                unsigned int index,
                                                int closed,
                                                CGPoint *point)
{
   unsigned int   i;
   unsigned int   j;
   unsigned int   limit;

   limit = closed ? polyline->count - 1 : polyline->count - 1 - index;
   for( i = 1; i <= limit; i++)
   {
      j = closed ? (index + i) % polyline->count : index + i;
      if( canvas_point_distance_squared( polyline->points[ j],
                                         polyline->points[ index]) > 0.000001)
      {
         *point = polyline->points[ j];
         return( 1);
      }
   }
   return( 0);
}


static int   canvas_stroke_polyline_start_geometry( struct canvas_stroke_polyline *polyline,
                                                    CGPoint subpathStart,
                                                    int *closed)
{
   if( ! *closed)
      return( 1);

   polyline->count = 0;
   *closed         = 0;
   return( canvas_stroke_polyline_add( polyline, subpathStart));
}


static int   canvas_stroke_polyline_add_quad( struct canvas_stroke_polyline *polyline,
                                              CGPoint start,
                                              CGPoint control,
                                              CGPoint end)
{
   CGFloat        t;
   CGFloat        x;
   CGFloat        y;
   CGFloat        length;
   unsigned int   i;
   unsigned int   steps;
   CGPoint        point;

   length = sqrt( canvas_point_distance_squared( start, control)) +
            sqrt( canvas_point_distance_squared( control, end));
   steps  = (unsigned int) ceil( length / 2.0);
   if( steps < 8)
      steps = 8;
   if( steps > 128)
      steps = 128;

   for( i = 1; i <= steps; i++)
   {
      t = (CGFloat) i / (CGFloat) steps;
      x = (1.0 - t) * (1.0 - t) * start.x +
          2.0 * (1.0 - t) * t * control.x +
          t * t * end.x;
      y = (1.0 - t) * (1.0 - t) * start.y +
          2.0 * (1.0 - t) * t * control.y +
          t * t * end.y;
      point = CGPointMake( x, y);
      if( ! canvas_stroke_polyline_add( polyline, point))
         return( 0);
   }
   return( 1);
}


static int   canvas_stroke_polyline_add_bezier( struct canvas_stroke_polyline *polyline,
                                                CGPoint start,
                                                CGPoint control1,
                                                CGPoint control2,
                                                CGPoint end)
{
   CGFloat        t;
   CGFloat        x;
   CGFloat        y;
   CGFloat        length;
   unsigned int   i;
   unsigned int   steps;
   CGPoint        point;

   length = sqrt( canvas_point_distance_squared( start, control1)) +
            sqrt( canvas_point_distance_squared( control1, control2)) +
            sqrt( canvas_point_distance_squared( control2, end));
   steps  = (unsigned int) ceil( length / 2.0);
   if( steps < 8)
      steps = 8;
   if( steps > 128)
      steps = 128;

   for( i = 1; i <= steps; i++)
   {
      t = (CGFloat) i / (CGFloat) steps;
      x = (1.0 - t) * (1.0 - t) * (1.0 - t) * start.x +
          3.0 * (1.0 - t) * (1.0 - t) * t * control1.x +
          3.0 * (1.0 - t) * t * t * control2.x +
          t * t * t * end.x;
      y = (1.0 - t) * (1.0 - t) * (1.0 - t) * start.y +
          3.0 * (1.0 - t) * (1.0 - t) * t * control1.y +
          3.0 * (1.0 - t) * t * t * control2.y +
          t * t * t * end.y;
      point = CGPointMake( x, y);
      if( ! canvas_stroke_polyline_add( polyline, point))
         return( 0);
   }
   return( 1);
}


static int   canvas_stroke_polyline_add_arc( struct canvas_stroke_polyline *polyline,
                                             CGPoint start,
                                             CGPoint center,
                                             CGPoint end)
{
   CGFloat        angle;
   CGFloat        endAngle;
   CGFloat        length;
   CGFloat        radius;
   CGFloat        startAngle;
   CGFloat        sweep;
   unsigned int   i;
   unsigned int   steps;
   CGPoint        point;

   radius     = sqrt( canvas_point_distance_squared( start, center));
   startAngle = atan2( start.y - center.y, start.x - center.x);
   endAngle   = atan2( end.y - center.y, end.x - center.x);
   sweep      = endAngle - startAngle;
   while( sweep > M_PI)
      sweep -= 2.0 * M_PI;
   while( sweep < -M_PI)
      sweep += 2.0 * M_PI;

   length = fabs( sweep) * radius;
   steps  = (unsigned int) ceil( length / 2.0);
   if( steps < 8)
      steps = 8;
   if( steps > 128)
      steps = 128;

   for( i = 1; i <= steps; i++)
   {
      angle = startAngle + sweep * (CGFloat) i / (CGFloat) steps;
      point = CGPointMake( center.x + radius * cos( angle),
                           center.y + radius * sin( angle));
      if( ! canvas_stroke_polyline_add( polyline, point))
         return( 0);
   }
   return( 1);
}


static int   canvas_stroke_polyline_hit( struct canvas_stroke_polyline *polyline,
                                         CGPoint point,
                                         int closed,
                                         CGFloat halfWidth,
                                         int lineCap,
                                         int lineJoin,
                                         CGFloat miterLimit)
{
   unsigned int   i;
   unsigned int   segments;
   CGPoint        end;
   CGPoint        next;
   CGPoint        previous;
   CGPoint        start;
   CGPoint        vertex;

   if( polyline->count < 2)
      return( 0);

   segments = closed ? polyline->count : polyline->count - 1;
   for( i = 0; i < segments; i++)
   {
      start = polyline->points[ i];
      end   = polyline->points[ (i + 1) % polyline->count];
      if( canvas_point_in_stroke_rectangle( point, start, end, halfWidth, 0.0, 0.0))
         return( 1);
   }

   if( closed)
   {
      for( i = 0; i < polyline->count; i++)
      {
         vertex = polyline->points[ i];
         if( ! canvas_stroke_polyline_previous_point( polyline, i, 1, &previous))
            continue;
         if( ! canvas_stroke_polyline_next_point( polyline, i, 1, &next))
            continue;
         if( canvas_point_in_join( point, previous, vertex, next,
                                   halfWidth, lineJoin, miterLimit))
            return( 1);
      }
      return( 0);
   }

   for( i = 1; i + 1 < polyline->count; i++)
   {
      vertex = polyline->points[ i];
      if( ! canvas_stroke_polyline_previous_point( polyline, i, 0, &previous))
         continue;
      if( ! canvas_stroke_polyline_next_point( polyline, i, 0, &next))
         continue;
      if( canvas_point_in_join( point, previous, vertex, next,
                                halfWidth, lineJoin, miterLimit))
         return( 1);
   }

   if( lineCap == CGLineCapRound)
   {
      if( canvas_point_in_disc( point, polyline->points[ 0], halfWidth) ||
          canvas_point_in_disc( point, polyline->points[ polyline->count - 1], halfWidth))
         return( 1);
   }
   else
      if( lineCap == CGLineCapSquare)
      {
         if( canvas_stroke_polyline_next_point( polyline, 0, 0, &next) &&
             canvas_point_in_stroke_rectangle( point,
                                               polyline->points[ 0],
                                               next,
                                               halfWidth, halfWidth, 0.0))
            return( 1);
         if( canvas_stroke_polyline_previous_point( polyline, polyline->count - 1, 0, &previous) &&
             canvas_point_in_stroke_rectangle( point,
                                               previous,
                                               polyline->points[ polyline->count - 1],
                                               halfWidth, 0.0, halfWidth))
            return( 1);
      }

   return( 0);
}


static int   canvas_path_contains_stroke_point( CGPath *path,
                                                CGPoint point,
                                                CGFloat halfWidth,
                                                int lineCap,
                                                int lineJoin,
                                                CGFloat miterLimit)
{
   float                              *f;
   float                              *sentinel;
   int                                closed;
   int                                command;
   int                                result;
   unsigned int                       count;
   struct canvas_stroke_polyline      polyline;
   CGPoint                            center;
   CGPoint                            control1;
   CGPoint                            control2;
   CGPoint                            current;
   CGPoint                            end;
   CGPoint                            subpathStart;

   if( ! path)
      return( 0);

   memset( &polyline, 0, sizeof( polyline));
   count        = _mulle_floatarray_get_count( &path->_floats);
   f            = _mulle_floatarray_get_floats( &path->_floats);
   sentinel     = &f[ count];
   current      = CGPointMake( 0.0, 0.0);
   subpathStart = current;
   closed       = 0;
   result       = 0;

   while( f < sentinel && ! result)
   {
      command = (int) *f++;
      switch( command)
      {
      case CGPathMoveCommand:
         result = canvas_stroke_polyline_hit( &polyline, point, closed,
                                              halfWidth, lineCap, lineJoin, miterLimit);
         if( result)
            break;
         polyline.count = 0;
         current.x      = *f++;
         current.y      = *f++;
         subpathStart   = current;
         closed         = 0;
         if( ! canvas_stroke_polyline_add( &polyline, current))
            goto done;
         break;

      case CGPathLineCommand:
         if( ! canvas_stroke_polyline_start_geometry( &polyline, subpathStart, &closed))
            goto done;
         end.x = *f++;
         end.y = *f++;
         if( ! canvas_stroke_polyline_add( &polyline, end))
            goto done;
         current = end;
         break;

      case CGPathQuadCommand:
         if( ! canvas_stroke_polyline_start_geometry( &polyline, subpathStart, &closed))
            goto done;
         control1.x = *f++;
         control1.y = *f++;
         end.x      = *f++;
         end.y      = *f++;
         if( ! canvas_stroke_polyline_add_quad( &polyline, current, control1, end))
            goto done;
         current = end;
         break;

      case CGPathBezierCommand:
         if( ! canvas_stroke_polyline_start_geometry( &polyline, subpathStart, &closed))
            goto done;
         control1.x = *f++;
         control1.y = *f++;
         control2.x = *f++;
         control2.y = *f++;
         end.x      = *f++;
         end.y      = *f++;
         if( ! canvas_stroke_polyline_add_bezier( &polyline, current, control1, control2, end))
            goto done;
         current = end;
         break;

      case CGPathCircleSegmentCommand:
         if( ! canvas_stroke_polyline_start_geometry( &polyline, subpathStart, &closed))
            goto done;
         center.x = *f++;
         center.y = *f++;
         end.x    = *f++;
         end.y    = *f++;
         if( ! canvas_stroke_polyline_add_arc( &polyline, current, center, end))
            goto done;
         current = end;
         break;

      case CGPathCloseSubpathCommand:
         result = canvas_stroke_polyline_hit( &polyline, point, 1,
                                              halfWidth, lineCap, lineJoin, miterLimit);
         if( result)
            break;
         polyline.count = 0;
         current        = subpathStart;
         closed         = 1;
         if( ! canvas_stroke_polyline_add( &polyline, current))
            goto done;
         break;

      case CGPathFillStyleCommand:
         (void) *f++;
         break;

      default:
         goto done;
      }
   }

   if( ! result)
      result = canvas_stroke_polyline_hit( &polyline, point, closed,
                                           halfWidth, lineCap, lineJoin, miterLimit);

done:
   free( polyline.points);
   return( result);
}


static MulleUIResourceStorageKeyDefine( MulleGraphicsCanvasKey);


static uint32_t   shaderHash( char *s)
{
   uint32_t   hash;

   hash = 2166136261u;
   while( *s)
   {
      hash ^= (unsigned char) *s++;
      hash *= 16777619u;
   }
   return( hash);
}


static char   s_jsVertexSource[] =
   "attribute vec3 vert;\n"
   "varying vec2 fragTexCoord;\n"
   "varying vec2 vTextureCoord;\n"
   "void main() {\n"
   "   fragTexCoord = vTextureCoord = vert.xy * 0.5 + 0.5;\n"
   "   gl_Position  = vec4( vert, 1.0);\n"
   "}\n";


static int   compositeOperationFromUTF8String( char *s)
{
   if( ! s)
      return( CGCompositeOperationSourceOver);

   switch( *s)
   {
   case 's' :
      if( ! strncmp( "source-", s, 7))
      {
         s += 7;
         if( ! strcmp( "atop", s))
            return( CGCompositeOperationAtop);
         if( ! strcmp( "in", s))
            return( CGCompositeOperationSourceIn);
         if( ! strcmp( "out", s))
            return( CGCompositeOperationSourceOut);
         return( CGCompositeOperationSourceOver);
      }
      break;

   case 'd' :
      if( ! strncmp( "destination-", s, 12))
      {
         s += 12;
         if( ! strcmp( "atop", s))
            return( CGCompositeOperationDestinationAtop);
         if( ! strcmp( "in", s))
            return( CGCompositeOperationDestinationIn);
         if( ! strcmp( "out", s))
            return( CGCompositeOperationDestinationOut);
         if( ! strcmp( "over", s))
            return( CGCompositeOperationDestinationOver);
         return( CGCompositeOperationSourceOver);
      }
      break;

   case 'l' :
      if( ! strcmp( "lighter", s))
         return( CGCompositeOperationLighter);
      break;

   case 'c' :
      if( ! strcmp( "copy", s))
         return( CGCompositeOperationCopy);
      break;

   case 'x' :
      if( ! strcmp( "xor", s))
         return( CGCompositeOperationXOR);
      break;
   }
   return( CGCompositeOperationSourceOver);
}


static int   textureFlagsForRepetition( char *repetition, int imageFlags)
{
   int   flags;

   flags = imageFlags;
   if( ! repetition)
      return( flags);

   switch( *repetition)
   {
   case 'r' :
      if( ! strncmp( "repeat", repetition, 6))
      {
         repetition = &repetition[ 6];
         if( ! strcmp( "-x", repetition))
            flags = CGImageFlagRepeatX;
         else
            if( ! strcmp( "-y", repetition))
               flags = CGImageFlagRepeatY;
            else
               flags = CGImageFlagRepeatX | CGImageFlagRepeatY;
      }
      break;

   case 'n' :
      if( ! strncmp( "no-repeat", repetition, 9))
         flags = 0;
      break;
   }
   return( flags);
}


@implementation MulleGraphicsCanvas


+ (instancetype) canvasWithContext:(CGContext *) context
                             width:(CGFloat) width
                            height:(CGFloat) height
{
   MulleGraphicsCanvas   *canvas;

   canvas = [context resourceForKey:MulleUIResourceStorageKey( MulleGraphicsCanvasKey)];
   if( ! canvas)
   {
      canvas = [[[self alloc] initWithContext:context
                                       width:width
                                      height:height] autorelease];
      [context setResource:canvas
                    forKey:MulleUIResourceStorageKey( MulleGraphicsCanvasKey)];
   }
   else
      [canvas setCanvasWidth:width
                      height:height];
   return( canvas);
}


- (instancetype) initWithContext:(CGContext *) context
                           width:(CGFloat) width
                          height:(CGFloat) height
{
   self = [super init];
   if( self)
   {
      _context         = context;      // not retained
      _width           = width;
      _height          = height;
      _backgroundColor = CGColorMakeWithHexColor( 0x000000FF);
      _registry        = [[MulleGraphicsCanvasRegistry instance] retain];
      _path            = [[MulleGraphicsCanvasPath path] retain];
      _textAlign       = CGTextAlignCenter;
      _textBaseline    = CGTextAlignMiddle;
      _lineWidth       = 1.0;
      _lineCap         = CGLineCapButt;
      _lineJoin        = CGLineCapMiter;
      _miterLimit      = 10.0;
      _putImageHandle  = CGTextureIDInvalid;
      _putImageWidth   = 0;
      _putImageHeight  = 0;
   }
   return( self);
}


- (void) dealloc
{
   if( _context && _putImageHandle != CGTextureIDInvalid)
      CGContextDeleteImage( _context, _putImageHandle);

   [_path release];
   [_registry release];
   [super dealloc];
}


- (CGContext *) context
{
   return( _context);
}


- (CGAffineTransform) currentTransform
{
   return( CGContextCurrentTransform( _context));
}


- (void) didAddToContext:(CGContext *) context
{
   MULLE_C_UNUSED( context);
}


- (void) didRemoveFromContext:(CGContext *) context
{
   MULLE_C_UNUSED( context);
}


- (CGFloat) width
{
   return( _width);
}


- (CGFloat) height
{
   return( _height);
}


- (void) setCanvasWidth:(CGFloat) width
                height:(CGFloat) height
{
   _width  = width;
   _height = height;
}


- (CGColor) backgroundColor
{
   return( _backgroundColor);
}


- (void) setBackgroundColor:(CGColor) color
{
   _backgroundColor = color;
}


- (void) save
{
   CGContextSave( _context);
}


- (void) restore
{
   CGContextRestore( _context);
}


- (void) reset
{
   CGContextReset( _context);
   [self resetScissor];
   [self resetClip];
   [self clearRect:CGRectMake( 0.0, 0.0, _width, _height)];
}


- (void) resetTransform
{
   CGContextResetTransform( _context);
}


- (void) setTransformA:(CGFloat) a
                     b:(CGFloat) b
                     c:(CGFloat) c
                     d:(CGFloat) d
                     e:(CGFloat) e
                     f:(CGFloat) f
{
   CGAffineTransform   xf = { a, b, c, d, e, f };

   CGContextResetTransform( _context);
   CGContextTransform( _context, &xf);
}


- (void) transformA:(CGFloat) a
                  b:(CGFloat) b
                  c:(CGFloat) c
                  d:(CGFloat) d
                  e:(CGFloat) e
                  f:(CGFloat) f
{
   CGAffineTransform   xf = { a, b, c, d, e, f };

   CGContextTransform( _context, &xf);
}


- (void) rotate:(CGFloat) angle
{
   CGContextRotate( _context, angle);
}


- (void) skewX:(CGFloat) angle
{
   CGContextSkewX( _context, angle);
}


- (void) skewY:(CGFloat) angle
{
   CGContextSkewY( _context, angle);
}


- (void) scaleX:(CGFloat) x
              y:(CGFloat) y
{
   CGContextScale( _context, CGVectorMake( x, y));
}


- (void) translateX:(CGFloat) x
                  y:(CGFloat) y
{
   CGContextTranslate( _context, CGPointMake( x, y));
}


- (void) beginPath
{
   MulleGraphicsCanvasPath   *path;

   path = [MulleGraphicsCanvasPath path];
   [path retain];
   [_path release];
   _path = path;
   CGContextBeginPath( _context);
}


- (void) closePath
{
   CGContextClosePath( _context);
   [_path closePath];
}


- (void) moveToX:(CGFloat) x
               y:(CGFloat) y
{
   CGContextMoveTo( _context, CGPointMake( x, y));
   [_path moveToX:x
               y:y];
}


- (void) lineToX:(CGFloat) x
               y:(CGFloat) y
{
   CGContextLineTo( _context, CGPointMake( x, y));
   [_path lineToX:x
               y:y];
}


- (void) quadraticCurveToCX:(CGFloat) cx
                        cY:(CGFloat) cy
                         x:(CGFloat) x
                         y:(CGFloat) y
{
   CGContextQuadTo( _context, CGPointMake( cx, cy), CGPointMake( x, y));
   [_path quadraticCurveToCX:cx
                         cY:cy
                          x:x
                          y:y];
}


- (void) bezierCurveToC1X:(CGFloat) c1x
                     c1Y:(CGFloat) c1y
                     c2X:(CGFloat) c2x
                     c2Y:(CGFloat) c2y
                       x:(CGFloat) x
                       y:(CGFloat) y
{
   CGContextBezierTo( _context,
                      CGPointMake( c1x, c1y),
                      CGPointMake( c2x, c2y),
                      CGPointMake( x, y));
   [_path bezierCurveToC1X:c1x
                       c1Y:c1y
                       c2X:c2x
                       c2Y:c2y
                         x:x
                         y:y];
}


- (void) arcX:(CGFloat) x
            y:(CGFloat) y
       radius:(CGFloat) radius
   startAngle:(CGFloat) startAngle
     endAngle:(CGFloat) endAngle
counterClockwise:(BOOL) counterClockwise
{
   CGContextArcRadians( _context,
                        CACircleMakeWithCenterAndRadius( CGPointMake( x, y), radius),
                        startAngle,
                        endAngle,
                        counterClockwise ? CARotationDirectionCounterClockWise
                                         : CARotationDirectionClockWise);
   [_path arcX:x
             y:y
        radius:radius
    startAngle:startAngle
      endAngle:endAngle
counterClockwise:counterClockwise];
}


- (void) arcToX1:(CGFloat) x1
              y1:(CGFloat) y1
              x2:(CGFloat) x2
              y2:(CGFloat) y2
          radius:(CGFloat) radius
{
   CGContextArcTo( _context, CGPointMake( x1, y1), CGPointMake( x2, y2), radius);
   [_path arcToX1:x1
               y1:y1
               x2:x2
               y2:y2
           radius:radius];
}


- (void) rect:(CGRect) rect
{
   CGContextRect( _context, rect);
   [_path rect:rect];
}


- (void) roundRect:(CGRect) rect
            radius:(CGFloat) radius
{
   CGContextRoundedRect( _context, rect, radius);
   [_path roundRectVarying:rect
                   topLeft:radius
                  topRight:radius
               bottomRight:radius
                bottomLeft:radius];
}


- (void) roundRectVarying:(CGRect) rect
             topLeft:(CGFloat) topLeft
            topRight:(CGFloat) topRight
         bottomRight:(CGFloat) bottomRight
          bottomLeft:(CGFloat) bottomLeft
{
   struct MulleCornerInsets   insets;

   insets = MulleCornerInsetsMake( topLeft, topRight, bottomRight, bottomLeft);
   CGContextRoundedRectVarying( _context, rect, insets);
   [_path roundRectVarying:rect
                   topLeft:topLeft
                  topRight:topRight
               bottomRight:bottomRight
                bottomLeft:bottomLeft];
}


- (void) circleX:(CGFloat) x
               y:(CGFloat) y
          radius:(CGFloat) radius
{
   CGContextCircle( _context, CACircleMakeWithCenterAndRadius( CGPointMake( x, y), radius));
   [_path arcX:x
             y:y
        radius:radius
    startAngle:0.0
      endAngle:2.0 * M_PI
counterClockwise:NO];
}


- (void) ellipseX:(CGFloat) x
                y:(CGFloat) y
              rx:(CGFloat) rx
              ry:(CGFloat) ry
{
   CGContextEllipse( _context, CGPointMake( x, y), rx, ry);
   [_path ellipseX:x
                y:y
               rx:rx
               ry:ry
         rotation:0.0
       startAngle:0.0
         endAngle:2.0 * M_PI
 counterClockwise:NO];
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
   CGContextSave( _context);
   CGContextTranslate( _context, CGPointMake( x, y));
   CGContextRotate( _context, rotation);
   CGContextScale( _context, CGVectorMake( rx, ry));
   CGContextArcRadians( _context,
                        CACircleMakeWithCenterAndRadius( CGPointMake( 0.0, 0.0), 1.0),
                        startAngle,
                        endAngle,
                        counterClockwise ? CARotationDirectionCounterClockWise
                                         : CARotationDirectionClockWise);
   CGContextRestore( _context);

   [_path ellipseX:x
                y:y
               rx:rx
               ry:ry
         rotation:rotation
       startAngle:startAngle
         endAngle:endAngle
 counterClockwise:counterClockwise];
}


- (void) fill
{
   CGContextFill( _context);
}


- (void) stroke
{
   CGContextStroke( _context);
}


- (MulleGraphicsCanvasPath *) currentPath
{
   return( _path);
}


- (void) fillPath:(MulleGraphicsCanvasPath *) path
{
   if( ! path)
      return;

   CGContextBeginPath( _context);
   CGContextAddCGPath( _context, [path path]);
   CGContextFill( _context);
   restore_context_path( _context, _path);
}


- (void) strokePath:(MulleGraphicsCanvasPath *) path
{
   if( ! path)
      return;

   CGContextBeginPath( _context);
   CGContextAddCGPath( _context, [path path]);
   CGContextStroke( _context);
   restore_context_path( _context, _path);
}


- (BOOL) isPointInPath:(MulleGraphicsCanvasPath *) path
                     x:(CGFloat) x
                     y:(CGFloat) y
{
   CGPoint            point;
   CGAffineTransform  transform;

   if( ! path)
      return( NO);

   transform = CGContextCurrentTransform( _context);
   point     = CGPointApplyAffineTransform( CGPointMake( x, y),
                                            CGAffineTransformInvert( transform));
   return( CGPathContainsFillPoint( [path path], point) != 0);
}


- (BOOL) isPointInStroke:(MulleGraphicsCanvasPath *) path
                       x:(CGFloat) x
                       y:(CGFloat) y
{
   CGPoint            point;
   CGAffineTransform  transform;

   if( ! path)
      return( NO);

   if( _lineWidth <= 0.0)
      return( NO);

   transform = CGContextCurrentTransform( _context);
   point     = CGPointApplyAffineTransform( CGPointMake( x, y),
                                            CGAffineTransformInvert( transform));
   return( canvas_path_contains_stroke_point( [path path],
                                              point,
                                              _lineWidth / 2.0,
                                              _lineCap,
                                              _lineJoin,
                                              _miterLimit) != 0);
}


- (void) clearRect:(CGRect) rect
{
   CGContextSave( _context);
   {
      CGContextBeginPath( _context);
      CGContextGlobalCompositeOperation( _context, CGCompositeOperationCopy);
      CGContextFillColor( _context, CGColorMakeWithRGBA( 0.0, 0.0, 0.0, 0.0));
      CGContextRect( _context, rect);
      CGContextFill( _context);
   }
   CGContextRestore( _context);
   restore_context_path( _context, _path);
}


- (void) fillRect:(CGRect) rect
{
   CGContextBeginPath( _context);
   CGContextRect( _context, rect);
   CGContextFill( _context);
   restore_context_path( _context, _path);
}


- (void) strokeRect:(CGRect) rect
{
   CGContextBeginPath( _context);
   CGContextRect( _context, rect);
   CGContextStroke( _context);
   restore_context_path( _context, _path);
}


- (void) setFillStyleUTF8String:(char *) style
{
   CGColor   color;

   if( ! style)
      return;

   color = CGColorMakeWithUTF8String( style);
   CGContextTextColor( _context, color);
   CGContextTextBackgroundColor( _context, _backgroundColor);
   CGContextFillColor( _context, color);
}


- (void) setStrokeStyleUTF8String:(char *) style
{
   CGColor   color;

   if( ! style)
      return;

   color = CGColorMakeWithUTF8String( style);
   CGContextStrokeColor( _context, color);
}


- (void) setFillPaint:(MulleGraphicsCanvasPaint *) paint
{
   [paint applyFillToContext:_context];
}


- (void) setStrokePaint:(MulleGraphicsCanvasPaint *) paint
{
   [paint applyStrokeToContext:_context];
}


- (void) setGlobalAlpha:(CGFloat) alpha
{
   if( alpha < 0.0)
      alpha = 0.0;
   else
      if( alpha > 1.0)
         alpha = 1.0;
   CGContextGlobalAlpha( _context, alpha);
}


- (void) setGlobalCompositeOperationUTF8String:(char *) operation
{
   CGContextGlobalCompositeOperation( _context, compositeOperationFromUTF8String( operation));
}


- (void) setLineCapUTF8String:(char *) cap
{
   int   value;

   value = CGLineCapButt;
   if( cap)
   {
      if( ! strcmp( cap, "round"))
         value = CGLineCapRound;
      else
         if( ! strcmp( cap, "square"))
            value = CGLineCapSquare;
   }
   _lineCap = value;
   CGContextLineCap( _context, value);
}


- (void) setLineJoinUTF8String:(char *) join
{
   int   value;

   value = CGLineCapMiter;
   if( join)
   {
      if( ! strcmp( join, "round"))
         value = CGLineCapRound;
      else
         if( ! strcmp( join, "bevel"))
            value = CGLineCapBevel;
   }
   _lineJoin = value;
   CGContextLineJoin( _context, value);
}


- (void) setLineWidth:(CGFloat) width
{
   _lineWidth = width;
   CGContextStrokeWidth( _context, width);
}


- (void) setMiterLimit:(CGFloat) limit
{
   _miterLimit = limit;
   CGContextMiterLimit( _context, limit);
}


- (void) setFontUTF8String:(char *) font
{
   char    *name;
   char    *end;
   float   size;

   if( ! font)
      return;

   size = strtod( font, &end);
   if( end != font)
   {
      name = end;
      if( ! strncmp( "px", name, 2))
         name += 2;
   }
   else
   {
      size = 10.0;
      name = font;
   }

   while( *name == ' ')
      ++name;

   CGContextFontSize( _context, size);
   if( *name)
      CGContextFontFace( _context, name);
}


- (void) setTextAlignUTF8String:(char *) align
{
   int   value;

   value = CGTextAlignCenter;
   if( align)
   {
      switch( *align)
      {
      case 's' :
         if( ! strcmp( "start", align))
            value = CGTextAlignLeft;
         break;
      case 'e' :
         if( ! strcmp( "end", align))
            value = CGTextAlignRight;
         break;
      case 'l' :
         if( ! strcmp( "left", align))
            value = CGTextAlignLeft;
         break;
      case 'r' :
         if( ! strcmp( "right", align))
            value = CGTextAlignRight;
         break;
      case 'c' :
         if( ! strcmp( "center", align))
            value = CGTextAlignCenter;
         break;
      }
   }
   _textAlign = value;
   CGContextCombinedTextAlignment( _context, _textAlign | _textBaseline);
}


- (void) setTextBaselineUTF8String:(char *) baseline
{
   int   value;

   value = CGTextAlignMiddle;
   if( baseline)
   {
      switch( *baseline)
      {
      case 't' :
         if( ! strcmp( "top", baseline))
            value = CGTextAlignTop;
         break;
      case 'm' :
         if( ! strcmp( "middle", baseline))
            value = CGTextAlignMiddle;
         break;
      case 'b' :
         if( ! strcmp( "bottom", baseline))
            value = CGTextAlignBottom;
         break;
      case 'a' :
         if( ! strcmp( "alphabetic", baseline))
            value = CGTextAlignBaseline;
         break;
      case 'h' :
         if( ! strcmp( "hanging", baseline))
            value = CGTextAlignTop;
         break;
      case 'i' :
         if( ! strcmp( "ideographic", baseline))
            value = CGTextAlignBottom;
         break;
      }
   }
   _textBaseline = value;
   CGContextCombinedTextAlignment( _context, _textAlign | _textBaseline);
}


- (void) setFillColor:(CGColor) color
{
   CGContextFillColor( _context, color);
}


- (void) setStrokeColor:(CGColor) color
{
   CGContextStrokeColor( _context, color);
}


- (void) setTextColor:(CGColor) textColor
      backgroundColor:(CGColor) backgroundColor
{
   CGContextTextColor( _context, textColor);
   CGContextTextBackgroundColor( _context, backgroundColor);
}


- (void) setFontFaceUTF8String:(char *) name
{
   CGContextFontFace( _context, name);
}


- (void) setFontFaceId:(NSInteger) fontId
{
   CGContextFontFaceId( _context, (int) fontId);
}


- (void) setFontSize:(CGFloat) size
{
   CGContextFontSize( _context, size);
}


- (void) setFontBlur:(CGFloat) blur
{
   CGContextFontBlur( _context, blur);
}


- (void) setTextLetterSpacing:(CGFloat) spacing
{
   CGContextTextLetterSpacing( _context, spacing);
}


- (void) setTextLineHeight:(CGFloat) height
{
   CGContextTextLineHeight( _context, height);
}


- (void) setTextAlignmentValue:(NSInteger) alignment
{
   CGContextCombinedTextAlignment( _context, (int) alignment);
}


- (void) setLineCapValue:(NSInteger) cap
{
   CGContextLineCap( _context, (int) cap);
}


- (void) setPathWindingValue:(NSInteger) winding
{
   CGContextPathWinding( _context, (int) winding);
}


- (void) setGlobalCompositeOperationValue:(NSInteger) operation
{
   CGContextGlobalCompositeOperation( _context, operation);
}


- (void) setGlobalCompositeBlendFunc:(NSUInteger) sfactor
                              dfactor:(NSUInteger) dfactor
{
   CGContextGlobalCompositeBlendFunc( _context, sfactor, dfactor);
}


- (void) setGlobalCompositeBlendFuncSeparate:(NSUInteger) srcRGB
                                      dstRGB:(NSUInteger) dstRGB
                                    srcAlpha:(NSUInteger) srcAlpha
                                    dstAlpha:(NSUInteger) dstAlpha
{
   CGContextGlobalCompositeBlendFuncSeparate( _context, srcRGB, dstRGB, srcAlpha, dstAlpha);
}


- (void) setShapeAntiAlias:(BOOL) flag
{
   CGContextShapeAntiAlias( _context, flag);
}


- (void) setBezierTessellation:(NSInteger) mode
{
   CGContextBezierTessellation( _context, (int) mode);
}


- (void) fillTextUTF8String:(char *) text
                          x:(CGFloat) x
                          y:(CGFloat) y
{
   if( text)
      CGContextText( _context, CGPointMake( x, y), text, strlen( text));
}


- (void) textUTF8String:(char *) text
                      x:(CGFloat) x
                      y:(CGFloat) y
{
   [self fillTextUTF8String:text
                          x:x
                          y:y];
}


- (void) textBoxUTF8String:(char *) text
                         x:(CGFloat) x
                         y:(CGFloat) y
                     width:(CGFloat) width
{
   if( text)
      CGContextTextBox( _context, CGPointMake( x, y), width, text, strlen( text));
}


- (CGRect) textBoundsForUTF8String:(char *) text
{
   CGTextBoundsInfo   info;

   info = CGContextTextBoundsInfo( _context, CGPointMake( 0, 0), text, strlen( text));
   return( info.bounds);
}


- (void) drawImageTexture:(CGTextureID) texture
              imageWidth:(CGFloat) imageWidth
             imageHeight:(CGFloat) imageHeight
               sourceRect:(CGRect) sourceRect
          destinationRect:(CGRect) destinationRect
{
   CGFloat   ax;
   CGFloat   ay;
   CGRect    patternRect;

   ax = destinationRect.size.width / sourceRect.size.width;
   ay = destinationRect.size.height / sourceRect.size.height;

   patternRect = CGRectMake( destinationRect.origin.x - sourceRect.origin.x * ax,
                             destinationRect.origin.y - sourceRect.origin.y * ay,
                             imageWidth * ax,
                             imageHeight * ay);

   CGContextSetFillImagePattern( _context, texture, patternRect, 0, 1.0);
   CGContextBeginPath( _context);
   CGContextRect( _context, destinationRect);
   CGContextFill( _context);
}


- (MulleGraphicsCanvasPaint *) createPatternWithImage:(CGImage *) image
                                            repetition:(char *) repetition
{
   CGImage      *patternImage;
   CGPixelSize  size;
   int          flags;
   int          imageFlags;

   if( ! image)
      return( nil);

   imageFlags = (int) [image textureFlags];
   flags      = textureFlagsForRepetition( repetition, imageFlags);
   patternImage = image;
   if( flags != imageFlags)
   {
      patternImage = [_registry imageAliasForImage:image
                                      textureFlags:flags
                                           context:_context];
      if( ! patternImage)
         return( nil);
   }

   size = [image bitmapSize];
   return( [MulleGraphicsCanvasPaint imagePatternWithImage:[patternImage textureID]
                                                     rect:CGRectMake( 0, 0, size.width, size.height)
                                                    angle:0
                                                    alpha:1.0]);
}


- (struct CGBitmap) imageDataForRect:(CGPixelRect) rect
{
   struct CGBitmap         bitmap;
   struct CGBitmap         converted;
   struct CGBitmapInfo     info;

   if( rect.size.width < 1 || rect.size.height < 1)
      return( CGBitmapNull);

   bitmap = [_context readFramebufferBitmap:rect
                       framebufferBitmapType:CGFramebufferRGBABytes
                                   allocator:NULL];
   if( CGBitmapIsNull( bitmap))
      return( CGBitmapNull);

   info = CGBitmapInfoMake( bitmap.info.size, 0, CGBitmapEncodingRGBABytes);
   if( CGBitmapNeedsConversion( bitmap, info))
   {
      converted = CGBitmapConvert( bitmap, info, NULL);
      CGBitmapDone( bitmap);
      bitmap = converted;
   }
   return( bitmap);
}


- (void) putImageDataBytes:(unsigned char *) bytes
                     width:(int) width
                    height:(int) height
                         x:(int) x
                         y:(int) y
                    dirtyX:(int) dirtyX
                    dirtyY:(int) dirtyY
                dirtyWidth:(int) dirtyWidth
               dirtyHeight:(int) dirtyHeight
{
   CGPixelSize   size;
   CGRect        patternRect;
   CGRect        dstRect;

   size = CGPixelSizeMake( (CGFloat) width, (CGFloat) height);
   if( _putImageHandle == CGTextureIDInvalid ||
       _putImageWidth != width ||
       _putImageHeight != height)
   {
      if( _putImageHandle != CGTextureIDInvalid)
         CGContextDeleteImage( _context, _putImageHandle);

      _putImageHandle = CGContextCreateImageRGBA( _context,
                                                  size,
                                                  CGImageFlagNearest,
                                                  bytes);
      if( _putImageHandle == CGTextureIDInvalid)
      {
         _putImageWidth  = 0;
         _putImageHeight = 0;
         return;
      }
      _putImageWidth  = width;
      _putImageHeight = height;
   }
   else
      CGContextUpdateImage( _context, _putImageHandle, bytes);

   patternRect = CGRectMake( x, y, width, height);
   dstRect     = CGRectMake( x + dirtyX, y + dirtyY, dirtyWidth, dirtyHeight);

   CGContextSave( _context);
   {
      CGContextResetTransform( _context);
      CGContextGlobalAlpha( _context, 1.0);
      CGContextGlobalCompositeOperation( _context, CGCompositeOperationCopy);
      CGContextShapeAntiAlias( _context, NO);
      CGContextSetFillImagePattern( _context, _putImageHandle, patternRect, 0, 1.0);
      CGContextBeginPath( _context);
      CGContextRect( _context, dstRect);
      CGContextFill( _context);
   }
   CGContextRestore( _context);
}


- (CGFramebuffer *) createLayerWithWidth:(CGFloat) width
                                 height:(CGFloat) height
{
   CGFramebuffer   *framebuffer;

   if( width < 1.0 || height < 1.0)
      return( nil);

   framebuffer = [_context framebufferWithSize:CGPixelSizeMake( (NSInteger) width, (NSInteger) height)
                                  textureFlags:0
                                nameUTF8String:"js layer"];
   if( framebuffer)
      [_registry addFramebuffer:framebuffer];
   return( framebuffer);
}


- (BOOL) setTarget:(CGFramebuffer *) framebuffer
{
   struct CGFrameInfo   frameInfo;

   if( ! framebuffer)
   {
      if( ! [_registry popContext:_context])
         return( NO);

      [_context getCurrentFrameInfo:&frameInfo];
      [self setCanvasWidth:frameInfo.window.frame.size.width
                    height:frameInfo.window.frame.size.height];
      return( YES);
   }

   if( [framebuffer context] != _context)
      return( NO);

   [_registry pushContext:_context
              framebuffer:framebuffer];
   [self setCanvasWidth:[framebuffer bitmapSize].width
                 height:[framebuffer bitmapSize].height];
   return( YES);
}


- (CGFramebuffer *) applyShaderToLayer:(CGFramebuffer *) layer
                        fragmentSource:(char *) source
                              uniforms:(struct CGUniform *) uniforms
                                 count:(NSUInteger) count
                                target:(CGFramebuffer *) target
{
   CGShaderID                shader;
   CGImage                   *image;
   char                      name[ 64];
   char                      *fragmentSource;
   char                      *line;
   size_t                    length;
   struct CGShaderUTF8Sources sources;

   if( ! source || ! layer || [layer context] != _context)
      return( nil);
   if( target && ([target context] != _context || target == layer))
      return( nil);

   length = strlen( source) + 64;
   fragmentSource = malloc( length);
   if( ! fragmentSource)
      return( nil);

   if( ! strncmp( source, "#version", 8))
   {
      line = strchr( source, '\n');
      if( line)
      {
         size_t   prefixLength;

         prefixLength = (size_t) (line - source);
         memcpy( fragmentSource, source, prefixLength);
         snprintf( fragmentSource + prefixLength, length - prefixLength,
                   "\n#define uTexture u_tex0\n%s", line + 1);
      }
      else
         snprintf( fragmentSource, length, "%s", source);
   }
   else
      snprintf( fragmentSource, length, "#define uTexture u_tex0\n%s", source);

   snprintf( name, sizeof( name), "js_%08x", shaderHash( fragmentSource));

   shader = [_context _shaderWithNameUTF8String:name];
   if( ! shader)
   {
      sources.name           = name;
      sources.vertexSource   = s_jsVertexSource;
      sources.fragmentSource = fragmentSource;
      sources.geometrySource = NULL;
      sources.backends       = NULL;
      shader                 = [_context compileShaderWithShaderSources:&sources];
   }

   image = nil;
   if( shader)
      image = [_context imageByRenderingImage:(CGImage *) layer
                                   withShader:shader
                                     uniforms:uniforms
                                        count:count
                                       target:target];

   free( fragmentSource);

   if( image && ! target)
      [_registry addFramebuffer:(CGFramebuffer *) image];
   return( (CGFramebuffer *) image);
}


- (void) setupForEffectRender
{
   void   (*setup)( CGContext *);

   //
   // The effect pass is provided by a GPU backend, not by MulleCG itself.
   // Resolve it at runtime so that a plain Canvas build does not have to link
   // a GL backend just because this optional extension is present.
   //
   setup = (void (*)( CGContext *)) dlsym( RTLD_DEFAULT, "CGContextSetupForEffectRender");
   if( setup)
      (*setup)( _context);
}


- (void) compositeImage:(CGFramebuffer *) image
                   rect:(CGRect) rect
{
   if( ! image || [image context] != _context)
      return;
   if( rect.size.width < 1.0 || rect.size.height < 1.0)
      return;

   CGContextSave( _context);
   {
      CGContextResetTransform( _context);
      CGContextGlobalAlpha( _context, 1.0);
      CGContextGlobalCompositeOperation( _context, CGCompositeOperationCopy);
      CGContextShapeAntiAlias( _context, NO);
      CGContextSetFillImagePattern( _context, [image textureID], rect, 0, 1.0);
      CGContextBeginPath( _context);
      CGContextRect( _context, rect);
      CGContextFill( _context);
   }
   CGContextRestore( _context);
}


- (void) scissor:(CGRect) rect
{
   CGContextScissor( _context, rect);
}


- (void) intersectScissor:(CGRect) rect
{
   CGContextIntersectScissor( _context, rect);
}


- (void) resetScissor
{
   CGContextResetScissor( _context);
}


- (void) clip
{
   CGContextClip( _context);
}


- (void) clipPath:(MulleGraphicsCanvasPath *) path
{
   if( ! path)
      return;

   CGContextBeginPath( _context);
   CGContextAddCGPath( _context, [path path]);
   CGContextClip( _context);
   restore_context_path( _context, _path);
}


- (void) resetClip
{
   CGContextResetClip( _context);
}

@end
