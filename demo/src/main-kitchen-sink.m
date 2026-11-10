//
//  main-kitchen-sink.m
//  demo
//
//  A native Canvas 2D kitchen sink. It renders headlessly through aex-gl and
//  writes a PNG, so it does not need a window, a display or a JavaScript host.
//

#define _GNU_SOURCE

#import "import-private.h"

#import "MulleGraphicsCanvas.h"

#if defined( __has_include)
# if __has_include( <mulle-aex-gl/gl_es2_impl.h>)
#  include <mulle-aex-gl/gl_es2_impl.h>
#  define HAVE_MULLE_AEX_GL 1
# endif
#endif

#if defined( HAVE_MULLE_AEX_GL)

#include <math.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>

#ifndef M_PI
# define M_PI   3.14159265358979323846
#endif

#define CANVAS_WIDTH   1280
#define CANVAS_HEIGHT  800
#define TWO_PI         (2.0 * M_PI)

#define PANEL_X0       24
#define PANEL_X1       440
#define PANEL_X2       856
#define PANEL_Y0       90
#define PANEL_Y1       324
#define PANEL_Y2       558
#define PANEL_WIDTH    400
#define PANEL_HEIGHT   218

// The paths panel borrows 50 pixels from the transforms panel, so the path
// clip example gets a full size star.
#define PANEL_HEIGHT_PATHS       268
#define PANEL_HEIGHT_TRANSFORMS  168
#define PANEL_Y1_TRANSFORMS      (PANEL_Y0 + PANEL_HEIGHT_PATHS + 32)


@interface CanvasKitchenSinkSurface : NSObject < UIOSGraphicsContext>
{
   CGPixelSize   _pixelSize;
}

- (instancetype) initWithPixelSize:(CGPixelSize) pixelSize;
- (BOOL) activate;

@end


@implementation CanvasKitchenSinkSurface

- (instancetype) initWithPixelSize:(CGPixelSize) pixelSize
{
   _pixelSize = pixelSize;
   return( self);
}


- (UIGraphicsBackend) backend
{
   return( UIGraphicsBackendGLES2);
}


- (NSThread *) activeThread
{
   return( [NSThread currentThread]);
}


- (BOOL) activate
{
   return( aex_gl_es2_context_init( 32, 16, 32,
                                   (int) _pixelSize.width,
                                   (int) _pixelSize.height) == 0);
}

@end


static CGColor   rgba( CGFloat r, CGFloat g, CGFloat b, CGFloat a)
{
   return( CGColorMakeWithRGBA( r, g, b, a));
}


static void   set_fill( MulleGraphicsCanvas *canvas, CGFloat r, CGFloat g,
                        CGFloat b, CGFloat a)
{
   [canvas setFillColor:rgba( r, g, b, a)];
}


static void   set_stroke( MulleGraphicsCanvas *canvas, CGFloat r, CGFloat g,
                          CGFloat b, CGFloat a)
{
   [canvas setStrokeColor:rgba( r, g, b, a)];
}


static CGRect   panel_rect( CGFloat x, CGFloat y)
{
   return( CGRectMake( x, y, PANEL_WIDTH, PANEL_HEIGHT));
}


static CGRect   panel_rect_height( CGFloat x, CGFloat y, CGFloat height)
{
   return( CGRectMake( x, y, PANEL_WIDTH, height));
}


static void   panel_begin( MulleGraphicsCanvas *canvas,
                           CGRect rect, char *title)
{
   MulleGraphicsCanvasPaint   *paint;

   paint = [MulleGraphicsCanvasPaint linearGradientWithStart:rect.origin
                                                         end:CGPointMake( rect.origin.x,
                                                                          rect.origin.y + rect.size.height)];
   [paint addColorStop:0.0
                  color:rgba( 0.10, 0.13, 0.19, 0.97)];
   [paint addColorStop:1.0
                  color:rgba( 0.04, 0.06, 0.10, 0.97)];

   [canvas save];
   [canvas setFillPaint:paint];
   [canvas beginPath];
   [canvas roundRect:rect
              radius:14.0];
   [canvas fill];

   set_stroke( canvas, 1.0, 1.0, 1.0, 0.12);
   [canvas setLineWidth:1.0];
   [canvas beginPath];
   [canvas roundRect:rect
              radius:14.0];
   [canvas stroke];

   [canvas setFontFaceUTF8String:"sans"];
   [canvas setFontSize:15.0];
   [canvas setTextAlignUTF8String:"left"];
   [canvas setTextBaselineUTF8String:"top"];
   set_fill( canvas, 0.78, 0.86, 1.0, 1.0);
   [canvas fillTextUTF8String:title
                           x:rect.origin.x + 14.0
                           y:rect.origin.y + 10.0];
}


static void   panel_end( MulleGraphicsCanvas *canvas)
{
   [canvas restore];
}


static void   draw_background( MulleGraphicsCanvas *canvas, CGFloat t)
{
   MulleGraphicsCanvasPaint   *paint;
   CGFloat                    x;

   paint = [MulleGraphicsCanvasPaint linearGradientWithStart:CGPointMake( 0.0, 0.0)
                                                         end:CGPointMake( CANVAS_WIDTH,
                                                                          CANVAS_HEIGHT)];
   [paint addColorStop:0.0
                  color:rgba( 0.055, 0.075, 0.12, 1.0)];
   [paint addColorStop:1.0
                  color:rgba( 0.012, 0.018, 0.035, 1.0)];
   [canvas setFillPaint:paint];
   [canvas fillRect:CGRectMake( 0.0, 0.0, CANVAS_WIDTH, CANVAS_HEIGHT)];

   paint = [MulleGraphicsCanvasPaint radialGradientWithCenter:CGPointMake( CANVAS_WIDTH * 0.52,
                                                                           CANVAS_HEIGHT * 0.12)
                                                     innerRadius:20.0
                                                     outerRadius:760.0];
   [paint addColorStop:0.0
                  color:rgba( 0.20, 0.45, 0.75, 0.22 + 0.03 * sin( t * 0.7))];
   [paint addColorStop:1.0
                  color:rgba( 0.0, 0.0, 0.0, 0.0)];
   [canvas setFillPaint:paint];
   [canvas fillRect:CGRectMake( 0.0, 0.0, CANVAS_WIDTH, CANVAS_HEIGHT)];

   set_stroke( canvas, 1.0, 1.0, 1.0, 0.025);
   [canvas setLineWidth:1.0];
   for( x = 0.0; x <= CANVAS_WIDTH; x += 32.0)
   {
      [canvas beginPath];
      [canvas moveToX:x
                    y:0.0];
      [canvas lineToX:x
                    y:CANVAS_HEIGHT];
      [canvas stroke];
   }
   for( x = 0.0; x <= CANVAS_HEIGHT; x += 32.0)
   {
      [canvas beginPath];
      [canvas moveToX:0.0
                    y:x];
      [canvas lineToX:CANVAS_WIDTH
                    y:x];
      [canvas stroke];
   }
}


static void   draw_title( MulleGraphicsCanvas *canvas, CGFloat t)
{
   [canvas setFontFaceUTF8String:"sans"];
   [canvas setTextAlignUTF8String:"left"];
   [canvas setTextBaselineUTF8String:"top"];
   [canvas setTextLetterSpacing:1.5];
   [canvas setFontSize:34.0];
   [canvas setFontBlur:10.0];
   set_fill( canvas, 0.10, 0.75, 1.0, 0.35);
   [canvas fillTextUTF8String:"MulleGraphicsCanvas"
                           x:40.0
                           y:18.0];
   [canvas setFontBlur:0.0];
   set_fill( canvas, 0.92, 0.97, 1.0, 1.0);
   [canvas fillTextUTF8String:"MulleGraphicsCanvas"
                           x:40.0
                           y:18.0];

   [canvas setFontSize:15.0];
   [canvas setTextLetterSpacing:0.0];
   set_fill( canvas, 0.56, 0.67, 0.82, 1.0);
   [canvas fillTextUTF8String:"Canvas 2D kitchen sink - shapes, paths, paint, text, images, layers and shaders"
                           x:42.0
                           y:62.0];

   set_stroke( canvas, 0.20, 0.65, 1.0, 0.45 + 0.15 * sin( t * 1.3));
   [canvas setLineWidth:2.0];
   [canvas beginPath];
   [canvas moveToX:40.0
                 y:84.0];
   [canvas lineToX:40.0 + 260.0 + 70.0 * (0.5 + 0.5 * sin( t * 0.9))
                 y:84.0];
   [canvas stroke];
}


static void   draw_eyes( MulleGraphicsCanvas *canvas, CGRect rect,
                         CGFloat mx, CGFloat my, CGFloat t)
{
   MulleGraphicsCanvasPaint   *paint;
   CGFloat                    blink;
   CGFloat                    br;
   CGFloat                    d;
   CGFloat                    dx;
   CGFloat                    dy;
   CGFloat                    ex;
   CGFloat                    ey;
   CGFloat                    h;
   CGFloat                    lx;
   CGFloat                    ly;
   CGFloat                    rx;
   CGFloat                    ry;
   CGFloat                    w;
   CGFloat                    x;
   CGFloat                    y;

   x = rect.origin.x + 34.0;
   y = rect.origin.y + 42.0;
   w = rect.size.width - 68.0;
   h = rect.size.height - 54.0;

   ex = w * 0.23;
   ey = h * 0.5;
   lx = x + ex;
   ly = y + ey;
   rx = x + w - ex;
   ry = y + ey;
   br = (ex < ey ? ex : ey) * 0.5;
   blink = 1.0 - pow( sin( t * 0.5), 200.0) * 0.8;

   paint = [MulleGraphicsCanvasPaint linearGradientWithStart:CGPointMake( x, y + h * 0.5)
                                                         end:CGPointMake( x + w * 0.1, y + h)];
   [paint addColorStop:0.0
                  color:rgba( 0.0, 0.0, 0.0, 0.16)];
   [paint addColorStop:1.0
                  color:rgba( 0.0, 0.0, 0.0, 0.06)];
   [canvas setFillPaint:paint];
   [canvas beginPath];
   [canvas ellipseX:lx + 3.0
                 y:ly + 16.0
                rx:ex
                ry:ey];
   [canvas ellipseX:rx + 3.0
                 y:ry + 16.0
                rx:ex
                ry:ey];
   [canvas fill];

   paint = [MulleGraphicsCanvasPaint linearGradientWithStart:CGPointMake( x, y + h * 0.25)
                                                         end:CGPointMake( x + w * 0.1, y + h)];
   [paint addColorStop:0.0
                  color:rgba( 0.93, 0.95, 0.98, 1.0)];
   [paint addColorStop:1.0
                  color:rgba( 0.47, 0.52, 0.60, 1.0)];
   [canvas setFillPaint:paint];
   [canvas beginPath];
   [canvas ellipseX:lx
                 y:ly
                rx:ex
                ry:ey];
   [canvas ellipseX:rx
                 y:ry
                rx:ex
                ry:ey];
   [canvas fill];

   dx = (mx - rx) / (ex * 10.0);
   dy = (my - ry) / (ey * 10.0);
   d  = sqrt( dx * dx + dy * dy);
   if( d > 1.0)
   {
      dx /= d;
      dy /= d;
   }
   dx *= ex * 0.4;
   dy *= ey * 0.5;

   set_fill( canvas, 0.10, 0.12, 0.15, 1.0);
   [canvas beginPath];
   [canvas ellipseX:lx + dx
                 y:ly + dy + ey * 0.25 * (1.0 - blink)
                rx:br
                ry:br * blink];
   [canvas ellipseX:rx + dx
                 y:ry + dy + ey * 0.25 * (1.0 - blink)
                rx:br
                ry:br * blink];
   [canvas fill];

   paint = [MulleGraphicsCanvasPaint radialGradientWithCenter:CGPointMake( lx - ex * 0.25,
                                                                           ly - ey * 0.5)
                                                     innerRadius:ex * 0.1
                                                     outerRadius:ex * 0.75];
   [paint addColorStop:0.0
                  color:rgba( 1.0, 1.0, 1.0, 0.72)];
   [paint addColorStop:1.0
                  color:rgba( 1.0, 1.0, 1.0, 0.0)];
   [canvas setFillPaint:paint];
   [canvas beginPath];
   [canvas ellipseX:lx
                 y:ly
                rx:ex
                ry:ey];
   [canvas fill];

   paint = [MulleGraphicsCanvasPaint radialGradientWithCenter:CGPointMake( rx - ex * 0.25,
                                                                           ry - ey * 0.5)
                                                     innerRadius:ex * 0.1
                                                     outerRadius:ex * 0.75];
   [paint addColorStop:0.0
                  color:rgba( 1.0, 1.0, 1.0, 0.55)];
   [paint addColorStop:1.0
                  color:rgba( 1.0, 1.0, 1.0, 0.0)];
   [canvas setFillPaint:paint];
   [canvas beginPath];
   [canvas ellipseX:rx
                 y:ry
                rx:ex
                ry:ey];
   [canvas fill];

   [canvas setFontSize:12.0];
   [canvas setFontBlur:0.0];
   [canvas setTextAlignUTF8String:"center"];
   [canvas setTextBaselineUTF8String:"top"];
   set_fill( canvas, 0.55, 0.68, 0.82, 1.0);
   [canvas fillTextUTF8String:"gradients + ellipses + alpha"
                           x:rect.origin.x + rect.size.width / 2.0
                           y:rect.origin.y + rect.size.height - 22.0];
}


static void   draw_gradients( MulleGraphicsCanvas *canvas, CGRect rect)
{
   MulleGraphicsCanvasPaint   *paint;
   CGRect                     box;
   CGFloat                    x;
   CGFloat                    y;

   x = rect.origin.x + 16.0;
   y = rect.origin.y + 40.0;

   box = CGRectMake( x, y, 112.0, 74.0);
   paint = [MulleGraphicsCanvasPaint linearGradientWithStart:box.origin
                                                         end:CGPointMake( box.origin.x + box.size.width,
                                                                          box.origin.y + box.size.height)];
   [paint addColorStop:0.0
                  color:rgba( 0.0, 0.85, 1.0, 1.0)];
   [paint addColorStop:1.0
                  color:rgba( 0.95, 0.15, 0.55, 1.0)];
   [canvas setFillPaint:paint];
   [canvas beginPath];
   [canvas roundRect:box
              radius:12.0];
   [canvas fill];

   box = CGRectMake( x + 128.0, y, 112.0, 74.0);
   paint = [MulleGraphicsCanvasPaint radialGradientWithCenter:CGPointMake( box.origin.x + box.size.width / 2.0,
                                                                           box.origin.y + box.size.height / 2.0)
                                                     innerRadius:4.0
                                                     outerRadius:86.0];
   [paint addColorStop:0.0
                  color:rgba( 1.0, 0.95, 0.55, 1.0)];
   [paint addColorStop:1.0
                  color:rgba( 0.55, 0.05, 0.20, 1.0)];
   [canvas setFillPaint:paint];
   [canvas beginPath];
   [canvas roundRect:box
              radius:12.0];
   [canvas fill];

   box = CGRectMake( x + 256.0, y, 112.0, 74.0);
   paint = [MulleGraphicsCanvasPaint boxGradientWithRect:box
                                             cornerRadius:14.0
                                                  feather:16.0];
   [paint addColorStop:0.0
                  color:rgba( 0.20, 0.85, 0.40, 1.0)];
   [paint addColorStop:1.0
                  color:rgba( 0.02, 0.10, 0.08, 0.0)];
   [canvas setFillPaint:paint];
   [canvas beginPath];
   [canvas rect:box];
   [canvas fill];

   paint = [MulleGraphicsCanvasPaint linearGradientWithStart:CGPointMake( x, y + 96.0)
                                                         end:CGPointMake( x + 368.0, y + 96.0)];
   [paint addColorStop:0.0
                  color:rgba( 0.25, 0.55, 1.0, 1.0)];
   [paint addColorStop:1.0
                  color:rgba( 0.20, 0.95, 0.80, 1.0)];
   [canvas setStrokePaint:paint];
   [canvas setLineWidth:10.0];
   [canvas setLineCapUTF8String:"round"];
   [canvas beginPath];
   [canvas moveToX:x
                 y:y + 96.0];
   [canvas lineToX:x + 368.0
                 y:y + 96.0];
   [canvas stroke];
   [canvas setLineCapUTF8String:"butt"];

   // multi stop linear gradients
   box = CGRectMake( x, y + 122.0, 176.0, 44.0);
   paint = [MulleGraphicsCanvasPaint linearGradientWithStart:box.origin
                                                         end:CGPointMake( box.origin.x + box.size.width,
                                                                          box.origin.y)];
   [paint addColorStop:0.0
                  color:rgba( 0.90, 0.20, 0.20, 1.0)];
   [paint addColorStop:0.25
                  color:rgba( 0.95, 0.75, 0.20, 1.0)];
   [paint addColorStop:0.5
                  color:rgba( 0.30, 0.80, 0.35, 1.0)];
   [paint addColorStop:0.75
                  color:rgba( 0.25, 0.70, 0.90, 1.0)];
   [paint addColorStop:1.0
                  color:rgba( 0.30, 0.35, 0.85, 1.0)];
   [canvas setFillPaint:paint];
   [canvas beginPath];
   [canvas roundRect:box
              radius:10.0];
   [canvas fill];

   box = CGRectMake( x + 192.0, y + 122.0, 176.0, 44.0);
   paint = [MulleGraphicsCanvasPaint linearGradientWithStart:box.origin
                                                         end:CGPointMake( box.origin.x + box.size.width,
                                                                          box.origin.y)];
   [paint addColorStop:0.0
                  color:rgba( 0.10, 0.10, 0.14, 1.0)];
   [paint addColorStop:0.33
                  color:rgba( 0.10, 0.10, 0.14, 1.0)];
   [paint addColorStop:0.33
                  color:rgba( 0.95, 0.80, 0.30, 1.0)];
   [paint addColorStop:0.66
                  color:rgba( 0.95, 0.80, 0.30, 1.0)];
   [paint addColorStop:0.66
                  color:rgba( 0.30, 0.55, 0.95, 1.0)];
   [paint addColorStop:1.0
                  color:rgba( 0.30, 0.55, 0.95, 1.0)];
   [canvas setFillPaint:paint];
   [canvas beginPath];
   [canvas roundRect:box
              radius:10.0];
   [canvas fill];
}


static void   draw_paths( MulleGraphicsCanvas *canvas, CGRect rect)
{
   MulleGraphicsCanvasPath    *star;
   MulleGraphicsCanvasPath    *loop;
   MulleGraphicsCanvasPaint   *paint;
   BOOL                       hit;
   BOOL                       miss;
   CGFloat                    cx;
   CGFloat                    cy;
   CGFloat                    clipcx;
   CGFloat                    clipcy;
   CGFloat                    angle;
   int                        i;

   cx = rect.origin.x + 84.0;
   cy = rect.origin.y + 92.0;
   star = [MulleGraphicsCanvasPath pathWithSVGString:"M 0 -52 L 15 -16 L 54 -16 L 23 7 L 34 48 L 0 26 L -34 48 L -23 7 L -54 -16 L -15 -16 Z"];

   paint = [MulleGraphicsCanvasPaint linearGradientWithStart:CGPointMake( cx - 50.0, cy - 50.0)
                                                         end:CGPointMake( cx + 50.0, cy + 50.0)];
   [paint addColorStop:0.0
                  color:rgba( 1.0, 0.78, 0.15, 1.0)];
   [paint addColorStop:1.0
                  color:rgba( 1.0, 0.18, 0.18, 1.0)];

   [canvas save];
   [canvas translateX:cx
                   y:cy];
   [canvas scaleX:0.82
               y:0.82];
   [canvas setFillPaint:paint];
   [canvas fillPath:star];
   set_stroke( canvas, 1.0, 1.0, 1.0, 0.55);
   [canvas setLineWidth:1.5];
   [canvas strokePath:star];
   hit  = [canvas isPointInPath:star
                              x:cx
                              y:cy];
   miss = [canvas isPointInPath:star
                              x:cx + 80.0
                              y:cy + 80.0];
   if( hit)
   {
      set_fill( canvas, 1.0, 1.0, 1.0, 1.0);
      [canvas beginPath];
      [canvas circleX:0.0
                    y:0.0
               radius:3.5];
      [canvas fill];
   }
   [canvas restore];

   set_stroke( canvas, 0.25, 0.85, 1.0, 1.0);
   [canvas setLineWidth:3.0];
   [canvas setLineCapUTF8String:"round"];
   [canvas beginPath];
   [canvas moveToX:rect.origin.x + 180.0
                 y:rect.origin.y + 62.0];
   [canvas quadraticCurveToCX:rect.origin.x + 220.0
                           cY:rect.origin.y + 6.0
                            x:rect.origin.x + 258.0
                            y:rect.origin.y + 62.0];
   [canvas quadraticCurveToCX:rect.origin.x + 296.0
                           cY:rect.origin.y + 118.0
                            x:rect.origin.x + 338.0
                            y:rect.origin.y + 62.0];
   [canvas stroke];

   set_stroke( canvas, 0.95, 0.35, 0.85, 1.0);
   [canvas beginPath];
   [canvas moveToX:rect.origin.x + 180.0
                 y:rect.origin.y + 112.0];
   [canvas bezierCurveToC1X:rect.origin.x + 210.0
                          c1Y:rect.origin.y + 70.0
                          c2X:rect.origin.x + 240.0
                          c2Y:rect.origin.y + 164.0
                            x:rect.origin.x + 270.0
                            y:rect.origin.y + 112.0];
   [canvas bezierCurveToC1X:rect.origin.x + 300.0
                          c1Y:rect.origin.y + 70.0
                          c2X:rect.origin.x + 320.0
                          c2Y:rect.origin.y + 164.0
                            x:rect.origin.x + 350.0
                            y:rect.origin.y + 112.0];
   [canvas stroke];

   set_fill( canvas, 0.15, 0.75, 0.55, 0.85);
   [canvas beginPath];
   [canvas arcX:rect.origin.x + 204.0
              y:rect.origin.y + 150.0
         radius:22.0
     startAngle:0.2
       endAngle:M_PI * 1.55
counterClockwise:NO];
   [canvas fill];
   set_stroke( canvas, 0.8, 1.0, 0.9, 0.9);
   [canvas setLineWidth:2.0];
   [canvas stroke];

   [canvas beginPath];
   [canvas ellipseX:rect.origin.x + 300.0
                 y:rect.origin.y + 152.0
                rx:38.0
                ry:16.0
           rotation:0.45
         startAngle:0.0
           endAngle:TWO_PI - 0.000001
 counterClockwise:NO];
   set_fill( canvas, 0.35, 0.35, 1.0, 0.65);
   [canvas fill];
   [canvas stroke];

   // Arbitrary path clip in the lower half of the panel: the gradient is
   // filled into a box, but clipped to a pacman path, and the stripes are cut
   // off at the pacman edge. Same technique as --clip.
   clipcx = rect.origin.x + 96.0;
   clipcy = rect.origin.y + 196.0;

   paint = [MulleGraphicsCanvasPaint linearGradientWithStart:CGPointMake( clipcx - 40.0, clipcy - 40.0)
                                                         end:CGPointMake( clipcx + 40.0, clipcy + 40.0)];
   [paint addColorStop:0.0
                  color:rgba( 0.10, 0.85, 1.0, 1.0)];
   [paint addColorStop:0.55
                  color:rgba( 0.55, 0.35, 1.0, 1.0)];
   [paint addColorStop:1.0
                  color:rgba( 0.95, 0.15, 0.55, 1.0)];

   [canvas save];
   [canvas beginPath];
   [canvas moveToX:clipcx
                 y:clipcy];
   angle = 0.42;                 // mouth half angle, opening to the right
   [canvas lineToX:clipcx + cos( angle) * 34.0
                 y:clipcy + sin( angle) * 34.0];
   [canvas arcX:clipcx
              y:clipcy
         radius:34.0
     startAngle:angle
       endAngle:TWO_PI - angle
counterClockwise:NO];
   [canvas closePath];
   [canvas clip];

   [canvas setFillPaint:paint];
   [canvas beginPath];
   [canvas roundRect:CGRectMake( clipcx - 42.0, clipcy - 42.0, 84.0, 84.0)
              radius:6.0];
   [canvas fill];

   set_stroke( canvas, 1.0, 1.0, 1.0, 0.42);
   [canvas setLineWidth:2.5];
   [canvas beginPath];
   for( i = -3; i <= 3; i++)
   {
      [canvas moveToX:clipcx - 46.0
                    y:clipcy + (CGFloat) i * 12.0];
      [canvas lineToX:clipcx + 46.0
                    y:clipcy + (CGFloat) i * 12.0 + 22.0];
   }
   [canvas stroke];
   [canvas restore];

   [canvas setFontSize:9.5];
   [canvas setTextAlignUTF8String:"left"];
   [canvas setTextBaselineUTF8String:"bottom"];
   set_fill( canvas, 0.55, 0.68, 0.82, 1.0);
   [canvas fillTextUTF8String:"clip path"
                           x:clipcx + 50.0
                           y:clipcy + 8.0];

   [canvas beginPath];
   [canvas moveToX:rect.origin.x + 184.0
                 y:rect.origin.y + 232.0];
   [canvas arcToX1:rect.origin.x + 220.0
                y1:rect.origin.y + 232.0
                x2:rect.origin.x + 220.0
                y2:rect.origin.y + 206.0
            radius:14.0];
   [canvas lineToX:rect.origin.x + 310.0
                 y:rect.origin.y + 206.0];
   set_stroke( canvas, 1.0, 0.85, 0.25, 1.0);
   [canvas setLineWidth:3.0];
   [canvas stroke];

   loop = [MulleGraphicsCanvasPath path];
   [loop moveToX:rect.origin.x + 44.0
               y:rect.origin.y + 50.0];
   [loop bezierCurveToC1X:rect.origin.x + 8.0
                       c1Y:rect.origin.y + 25.0
                       c2X:rect.origin.x + 8.0
                       c2Y:rect.origin.y + 75.0
                         x:rect.origin.x + 44.0
                         y:rect.origin.y + 50.0];
   set_stroke( canvas, 0.5, 0.7, 1.0, 0.7);
   [canvas setLineWidth:1.0];
   [canvas strokePath:loop];

   [canvas setFontSize:11.0];
   [canvas setTextAlignUTF8String:"left"];
   [canvas setTextBaselineUTF8String:"bottom"];
   set_fill( canvas, 0.55, 0.68, 0.82, 1.0);
   [canvas fillTextUTF8String:hit && ! miss ? "SVG path, curves, arcs, arcTo, hit test: in, clip path"
                                            : "SVG path, curves, arcs, arcTo, hit test: OUT, clip path"
                           x:rect.origin.x + 16.0
                           y:rect.origin.y + rect.size.height - 12.0];
}


static void   draw_rectangles( MulleGraphicsCanvas *canvas, CGRect rect)
{
   CGRect   box;
   CGRect   hole;

   box = CGRectMake( rect.origin.x + 16.0, rect.origin.y + 42.0, 92.0, 58.0);
   set_fill( canvas, 0.20, 0.55, 1.0, 1.0);
   [canvas fillRect:box];

   box = CGRectMake( rect.origin.x + 122.0, rect.origin.y + 42.0, 92.0, 58.0);
   set_stroke( canvas, 0.25, 0.9, 0.75, 1.0);
   [canvas setLineWidth:4.0];
   [canvas strokeRect:box];

   box = CGRectMake( rect.origin.x + 228.0, rect.origin.y + 42.0, 92.0, 58.0);
   set_fill( canvas, 0.95, 0.45, 0.20, 1.0);
   [canvas beginPath];
   [canvas roundRect:box
              radius:18.0];
   [canvas fill];

   box = CGRectMake( rect.origin.x + 16.0, rect.origin.y + 118.0, 142.0, 58.0);
   set_fill( canvas, 0.75, 0.35, 0.95, 1.0);
   [canvas beginPath];
   [canvas roundRectVarying:box
                    topLeft:26.0
                   topRight:2.0
                bottomRight:26.0
                 bottomLeft:2.0];
   [canvas fill];

   box = CGRectMake( rect.origin.x + 174.0, rect.origin.y + 118.0, 146.0, 58.0);
   set_fill( canvas, 0.95, 0.95, 0.95, 1.0);
   [canvas beginPath];
   [canvas roundRect:box
              radius:12.0];
   [canvas fill];
   hole = CGRectMake( box.origin.x + 38.0, box.origin.y + 16.0,
                      box.size.width - 76.0, box.size.height - 32.0);
   [canvas clearRect:hole];
   set_stroke( canvas, 1.0, 0.25, 0.35, 1.0);
   [canvas setLineWidth:2.0];
   [canvas strokeRect:hole];

   [canvas save];
   [canvas scissor:CGRectMake( rect.origin.x + 334.0, rect.origin.y + 42.0, 50.0, 134.0)];
   set_stroke( canvas, 0.35, 0.85, 1.0, 0.9);
   [canvas setLineWidth:5.0];
   [canvas beginPath];
   for( box.origin.y = rect.origin.y + 36.0;
        box.origin.y < rect.origin.y + 180.0;
        box.origin.y += 14.0)
   {
      [canvas moveToX:rect.origin.x + 326.0
                    y:box.origin.y];
      [canvas lineToX:rect.origin.x + 392.0
                    y:box.origin.y + 18.0];
   }
   [canvas stroke];
   [canvas intersectScissor:CGRectMake( rect.origin.x + 342.0, rect.origin.y + 54.0, 34.0, 110.0)];
   set_fill( canvas, 1.0, 0.9, 0.25, 0.8);
   [canvas fillRect:CGRectMake( rect.origin.x + 334.0, rect.origin.y + 42.0, 50.0, 134.0)];
   [canvas resetScissor];
   [canvas restore];

   [canvas setFontSize:11.0];
   [canvas setTextAlignUTF8String:"left"];
   [canvas setTextBaselineUTF8String:"bottom"];
   set_fill( canvas, 0.55, 0.68, 0.82, 1.0);
   [canvas fillTextUTF8String:"fillRect, strokeRect, roundRect, varying corners, clearRect, scissor"
                           x:rect.origin.x + 16.0
                           y:rect.origin.y + rect.size.height - 12.0];
}


static void   draw_lines( MulleGraphicsCanvas *canvas, CGRect rect)
{
   CGFloat   x;
   CGFloat   y;

   x = rect.origin.x + 20.0;
   y = rect.origin.y + 58.0;
   set_stroke( canvas, 0.35, 0.80, 1.0, 1.0);
   [canvas setLineWidth:12.0];

   [canvas setLineCapUTF8String:"butt"];
   [canvas beginPath];
   [canvas moveToX:x
                 y:y];
   [canvas lineToX:x + 80.0
                 y:y];
   [canvas stroke];

   [canvas setLineCapUTF8String:"round"];
   [canvas beginPath];
   [canvas moveToX:x + 110.0
                 y:y];
   [canvas lineToX:x + 190.0
                 y:y];
   [canvas stroke];

   [canvas setLineCapUTF8String:"square"];
   [canvas beginPath];
   [canvas moveToX:x + 220.0
                 y:y];
   [canvas lineToX:x + 300.0
                 y:y];
   [canvas stroke];

   [canvas setLineCapUTF8String:"butt"];
   [canvas setLineWidth:14.0];
   set_stroke( canvas, 1.0, 0.55, 0.25, 1.0);

   [canvas setLineJoinUTF8String:"miter"];
   [canvas setMiterLimit:10.0];
   [canvas beginPath];
   [canvas moveToX:x
                 y:y + 48.0];
   [canvas lineToX:x + 44.0
                 y:y + 48.0];
   [canvas lineToX:x + 44.0
                 y:y + 92.0];
   [canvas stroke];

   [canvas setLineJoinUTF8String:"round"];
   [canvas beginPath];
   [canvas moveToX:x + 82.0
                 y:y + 48.0];
   [canvas lineToX:x + 126.0
                 y:y + 48.0];
   [canvas lineToX:x + 126.0
                 y:y + 92.0];
   [canvas stroke];

   [canvas setLineJoinUTF8String:"bevel"];
   [canvas beginPath];
   [canvas moveToX:x + 164.0
                 y:y + 48.0];
   [canvas lineToX:x + 208.0
                 y:y + 48.0];
   [canvas lineToX:x + 208.0
                 y:y + 92.0];
   [canvas stroke];

   [canvas setLineJoinUTF8String:"miter"];
   [canvas setLineWidth:3.0];
   set_stroke( canvas, 0.9, 0.35, 0.95, 1.0);
   [canvas beginPath];
   [canvas moveToX:x + 252.0
                 y:y + 58.0];
   [canvas lineToX:x + 300.0
                 y:y + 58.0];
   [canvas lineToX:x + 300.0
                 y:y + 106.0];
   [canvas stroke];

   [canvas save];
   [canvas setGlobalAlpha:0.65];
   [canvas setGlobalCompositeOperationUTF8String:"lighter"];
   set_fill( canvas, 1.0, 0.15, 0.20, 1.0);
   [canvas beginPath];
   [canvas circleX:x + 322.0
                 y:y + 80.0
            radius:32.0];
   [canvas fill];
   set_fill( canvas, 0.1, 0.55, 1.0, 1.0);
   [canvas beginPath];
   [canvas circleX:x + 348.0
                 y:y + 80.0
            radius:32.0];
   [canvas fill];
   [canvas restore];
   [canvas setGlobalCompositeOperationUTF8String:"source-over"];
   [canvas setGlobalAlpha:1.0];

   [canvas setFontSize:11.0];
   [canvas setTextAlignUTF8String:"left"];
   [canvas setTextBaselineUTF8String:"bottom"];
   set_fill( canvas, 0.55, 0.68, 0.82, 1.0);
   [canvas fillTextUTF8String:"lineCap, lineJoin, miterLimit, globalAlpha, lighter"
                           x:rect.origin.x + 16.0
                           y:rect.origin.y + rect.size.height - 12.0];
}


static void   draw_transforms( MulleGraphicsCanvas *canvas, CGRect rect)
{
   CGFloat   cx;
   CGFloat   cy;
   CGFloat   i;

   cx = rect.origin.x + rect.size.width / 2.0;
   cy = rect.origin.y + 84.0;

   [canvas save];
   [canvas translateX:cx
                   y:cy];
   [canvas rotate:0.18 + 0.22 * sin( 0.8)];
   [canvas scaleX:1.0
               y:0.82];
   [canvas skewX:0.12];
   [canvas skewY:0.06];

   for( i = 0.0; i < 3.0; i += 1.0)
   {
      set_fill( canvas, 0.15 + 0.28 * i, 0.55, 1.0 - 0.20 * i, 0.85);
      [canvas beginPath];
      [canvas roundRect:CGRectMake( -84.0 + i * 22.0,
                                    -46.0 + i * 15.0,
                                    100.0, 50.0)
                 radius:11.0];
      [canvas fill];
   }
   [canvas restore];

   [canvas save];
   [canvas setTransformA:1.0
                       b:0.0
                       c:0.0
                       d:1.0
                       e:rect.origin.x + 16.0
                       f:rect.origin.y + rect.size.height - 42.0];
   set_fill( canvas, 0.25, 0.35, 0.52, 1.0);
   [canvas fillRect:CGRectMake( 0.0, 0.0, 26.0, 26.0)];
   set_stroke( canvas, 0.82, 0.92, 1.0, 0.9);
   [canvas setLineWidth:1.0];
   [canvas beginPath];
   [canvas moveToX:0.0
                 y:0.0];
   [canvas lineToX:26.0
                 y:26.0];
   [canvas moveToX:26.0
                 y:0.0];
   [canvas lineToX:0.0
                 y:26.0];
   [canvas stroke];
   [canvas resetTransform];
   [canvas restore];

   [canvas setFontSize:11.0];
   [canvas setTextAlignUTF8String:"left"];
   [canvas setTextBaselineUTF8String:"bottom"];
   set_fill( canvas, 0.55, 0.68, 0.82, 1.0);
   [canvas fillTextUTF8String:"translate, rotate, scale, skew, setTransform"
                           x:rect.origin.x + 50.0
                           y:rect.origin.y + rect.size.height - 12.0];
}


static void   draw_text( MulleGraphicsCanvas *canvas, CGRect rect)
{
   CGRect   bounds;
   CGFloat  x;
   CGFloat  y;

   x = rect.origin.x + 16.0;
   y = rect.origin.y + 42.0;

   [canvas setFontFaceUTF8String:"sans"];
   [canvas setFontSize:16.0];
   [canvas setTextAlignUTF8String:"left"];
   [canvas setTextBaselineUTF8String:"top"];
   [canvas setTextLetterSpacing:0.8];
   [canvas setTextLineHeight:1.2];
   set_fill( canvas, 0.90, 0.96, 1.0, 1.0);
   [canvas fillTextUTF8String:"fillText with letterSpacing"
                           x:x
                           y:y];

   bounds = [canvas textBoundsForUTF8String:"textBoundsForUTF8String"];
   set_stroke( canvas, 1.0, 0.55, 0.25, 0.9);
   [canvas setLineWidth:1.0];
   [canvas strokeRect:CGRectMake( x + bounds.origin.x - 2.0,
                                  y + bounds.origin.y - 2.0,
                                  bounds.size.width + 4.0,
                                  bounds.size.height + 4.0)];
   [canvas setFontSize:14.0];
   [canvas setTextLetterSpacing:0.0];
   [canvas setTextLineHeight:1.15];
   set_fill( canvas, 0.86, 0.92, 1.0, 1.0);
   [canvas fillTextUTF8String:"textBoundsForUTF8String"
                           x:x
                           y:y + 28.0];

   set_fill( canvas, 0.70, 0.80, 0.95, 1.0);
   [canvas textBoxUTF8String:"textBox wraps a paragraph to the panel width. The font, line height and letter spacing are part of the Canvas state."
                            x:x
                            y:y + 58.0
                        width:rect.size.width - 150.0];

   [canvas setFontSize:32.0];
   [canvas setTextAlignUTF8String:"right"];
   [canvas setTextBaselineUTF8String:"top"];

   [canvas setFontBlur:18.0];
   set_fill( canvas, 0.05, 0.85, 1.0, 0.95);
   [canvas fillTextUTF8String:"glow"
                           x:rect.origin.x + rect.size.width - 16.0
                           y:y + 62.0];

   [canvas setFontBlur:11.0];
   set_fill( canvas, 0.20, 0.70, 1.0, 0.80);
   [canvas fillTextUTF8String:"glow"
                           x:rect.origin.x + rect.size.width - 16.0
                           y:y + 62.0];

   [canvas setFontBlur:4.0];
   set_fill( canvas, 0.75, 0.97, 1.0, 0.90);
   [canvas fillTextUTF8String:"glow"
                           x:rect.origin.x + rect.size.width - 16.0
                           y:y + 62.0];

   [canvas setFontBlur:0.0];
   set_fill( canvas, 0.96, 1.0, 1.0, 1.0);
   [canvas fillTextUTF8String:"glow"
                           x:rect.origin.x + rect.size.width - 16.0
                           y:y + 62.0];

   [canvas setFontSize:11.0];
   [canvas setTextAlignUTF8String:"left"];
   [canvas setTextBaselineUTF8String:"bottom"];
   set_fill( canvas, 0.55, 0.68, 0.82, 1.0);
   [canvas fillTextUTF8String:"fillText, textBox, textBounds, fontBlur, letterSpacing, lineHeight"
                           x:rect.origin.x + 16.0
                           y:rect.origin.y + rect.size.height - 12.0];
}


static void   draw_images( MulleGraphicsCanvas *canvas, CGRect rect,
                           CGImage *image)
{
   struct CGBitmap              bitmap;
   MulleGraphicsCanvasPaint    *pattern;
   CGPixelSize                 size;
   unsigned char               *bytes;
   unsigned char               pixels[ 32 * 32 * 4];
   int                         i;
   int                         j;
   int                         n;
   CGRect                      dst;

   size = [image bitmapSize];
   dst  = CGRectMake( rect.origin.x + 16.0, rect.origin.y + 44.0, 92.0, 92.0);
   [canvas drawImageTexture:[image textureID]
                imageWidth:size.width
               imageHeight:size.height
                 sourceRect:CGRectMake( 0.0, 0.0, size.width, size.height)
            destinationRect:dst];

   dst = CGRectMake( rect.origin.x + 124.0, rect.origin.y + 44.0, 150.0, 92.0);
   pattern = [canvas createPatternWithImage:image
                                 repetition:"repeat"];
   [canvas setFillPaint:pattern];
   [canvas beginPath];
   [canvas roundRect:dst
              radius:14.0];
   [canvas fill];

   n = 0;
   for( j = 0; j < 32; j++)
      for( i = 0; i < 32; i++)
      {
         pixels[ n++] = (unsigned char) (i * 8);
         pixels[ n++] = (unsigned char) (j * 8);
         pixels[ n++] = (unsigned char) ((i ^ j) * 8);
         pixels[ n++] = 255;
      }

   [canvas putImageDataBytes:pixels
                        width:32
                       height:32
                            x:(int) rect.origin.x + 292
                            y:(int) rect.origin.y + 52
                       dirtyX:0
                       dirtyY:0
                   dirtyWidth:32
                  dirtyHeight:32];

   bitmap = [canvas imageDataForRect:CGPixelRectMake( (int) rect.origin.x + 292,
                                                      (int) rect.origin.y + 52,
                                                      32, 32)];
   if( ! CGBitmapIsNull( bitmap))
   {
      bytes = bitmap.bytes;
      fprintf( stderr,
               "kitchen-sink: putImageData readback %d,%d,%d,%d\n",
               bytes[ 0], bytes[ 1], bytes[ 2], bytes[ 3]);
      CGBitmapDone( bitmap);
   }

   [canvas setFontSize:11.0];
   [canvas setTextAlignUTF8String:"left"];
   [canvas setTextBaselineUTF8String:"bottom"];
   set_fill( canvas, 0.55, 0.68, 0.82, 1.0);
   [canvas fillTextUTF8String:"drawImageTexture, createPattern, putImageData, imageDataForRect"
                           x:rect.origin.x + 16.0
                           y:rect.origin.y + rect.size.height - 12.0];
}


static void   draw_layers( MulleGraphicsCanvas *canvas, CGRect rect, CGFloat t)
{
   CGFramebuffer   *layer;
   CGFramebuffer   *filtered;
   CGRect          left;
   CGRect          right;
   char            *shader;
   struct CGUniform uniforms[ 1];

   layer = [canvas createLayerWithWidth:160.0
                                 height:110.0];
   if( ! layer)
      return;

   [canvas setTarget:layer];
   {
      set_fill( canvas, 0.10, 0.40, 0.90, 1.0);
      [canvas fillRect:CGRectMake( 0.0, 0.0, 160.0, 110.0)];
      set_fill( canvas, 1.0, 0.85, 0.20, 1.0);
      [canvas beginPath];
      [canvas circleX:54.0
                    y:54.0
               radius:34.0];
      [canvas fill];
      set_fill( canvas, 1.0, 0.20, 0.35, 0.85);
      [canvas beginPath];
      [canvas circleX:108.0
                    y:62.0
               radius:28.0];
      [canvas fill];
      set_stroke( canvas, 1.0, 1.0, 1.0, 0.9);
      [canvas setLineWidth:3.0];
      [canvas beginPath];
      [canvas moveToX:12.0
                    y:92.0];
      [canvas lineToX:148.0
                    y:18.0];
      [canvas stroke];
   }
   [canvas setTarget:nil];

   left  = CGRectMake( rect.origin.x + 18.0, rect.origin.y + 44.0, 160.0, 110.0);
   right = CGRectMake( rect.origin.x + 222.0, rect.origin.y + 44.0, 160.0, 110.0);

   [canvas compositeImage:layer
                     rect:left];

   shader = "precision mediump float;\n"
            "varying vec2 vTextureCoord;\n"
            "uniform sampler2D uTexture;\n"
            "uniform float uTime;\n"
            "vec3 thermalPalette( float t)\n"
            "{\n"
            "   return 0.5 + 0.5 * cos( 6.28318 *\n"
            "          ( t + vec3( 0.0, 0.33, 0.67)));\n"
            "}\n"
            "void main()\n"
            "{\n"
            "   vec2 uv = vTextureCoord;\n"
            "   vec2 wave = vec2( 0.018 * sin( uv.y * 18.0 + uTime * 2.0),\n"
            "                     0.010 * sin( uv.x * 23.0 - uTime * 1.5));\n"
            "   vec2 sampleUV = uv + wave;\n"
            "   float ca = 0.016;\n"
            "   vec3 c;\n"
            "   c.r = texture2D( uTexture, sampleUV + vec2( ca, 0.0)).r;\n"
            "   c.g = texture2D( uTexture, sampleUV).g;\n"
            "   c.b = texture2D( uTexture, sampleUV - vec2( ca, 0.0)).b;\n"
            "   float luminance = dot( c, vec3( 0.299, 0.587, 0.114));\n"
            "   vec3 thermal = thermalPalette( luminance * 1.7 + uv.y * 0.45 +\n"
            "                                  uTime * 0.04);\n"
            "   vec3 rgb = mix( c, thermal, 0.72);\n"
            "   rgb = floor( rgb * 4.0 + 0.5) / 4.0;\n"
            "   float scanline = 0.55 + 0.45 * sin( uv.y * 6.28318 * 55.0);\n"
            "   float band = smoothstep( 0.08, 0.0,\n"
            "                   abs( fract( uv.y - uTime * 0.15) - 0.5));\n"
            "   rgb = rgb * scanline + band * vec3( 0.10, 0.35, 0.45);\n"
            "   float vignette = 1.05 - 0.25 * length( uv - 0.5);\n"
            "   gl_FragColor = vec4( rgb * vignette, 1.0);\n"
            "}\n";
   uniforms[ 0].name       = "uTime";
   uniforms[ 0].type       = CGUniformTypeFloat;
   uniforms[ 0].floatValue = (float) t;
   filtered = [canvas applyShaderToLayer:layer
                          fragmentSource:shader
                                uniforms:uniforms
                                   count:1
                                  target:NULL];
   if( filtered)
   {
      [canvas compositeImage:filtered
                        rect:right];
   }
   else
   {
      set_fill( canvas, 1.0, 0.2, 0.2, 1.0);
      [canvas fillRect:right];
   }

   [canvas resetTransform];
   [canvas setFontSize:10.0];
   [canvas setTextAlignUTF8String:"center"];
   [canvas setTextBaselineUTF8String:"top"];
   set_fill( canvas, 0.55, 0.70, 0.88, 1.0);
   [canvas fillTextUTF8String:"source layer"
                           x:left.origin.x + left.size.width * 0.5
                           y:rect.origin.y + 168.0];
   set_fill( canvas, 0.35, 0.90, 1.0, 1.0);
   [canvas fillTextUTF8String:"shader output"
                           x:right.origin.x + right.size.width * 0.5
                           y:rect.origin.y + 168.0];

   [canvas setFontSize:11.0];
   [canvas setTextAlignUTF8String:"left"];
   [canvas setTextBaselineUTF8String:"bottom"];
   set_fill( canvas, 0.55, 0.68, 0.82, 1.0);
   [canvas fillTextUTF8String:"createLayer, setTarget, applyShaderToLayer, compositeImage"
                           x:rect.origin.x + 16.0
                           y:rect.origin.y + rect.size.height - 12.0];
}


static void   draw_footer( MulleGraphicsCanvas *canvas, CGFloat t)
{
   [canvas setFontSize:11.0];
   [canvas setTextAlignUTF8String:"right"];
   [canvas setTextBaselineUTF8String:"bottom"];
   set_fill( canvas, 0.40, 0.52, 0.68, 1.0);
   [canvas fillTextUTF8String:"native MulleGraphicsCanvas demo - headless aex-gl, no window required"
                           x:CANVAS_WIDTH - 24.0
                           y:CANVAS_HEIGHT - 8.0];
   (void) t;
}


static int   g_draw_clip_mode;
static int   g_clip_hard_mode;


//
// Exercises path clipping: the same gradient box twice, once unclipped as a
// control, once clipped to a ten point star. The star is concave, so it also
// checks that the mask is filled with proper (even odd) coverage.
//
static void   draw_clip_frame( MulleGraphicsCanvas *canvas)
{
   MulleGraphicsCanvasPaint   *paint;
   CGRect                     control;
   CGRect                     clipped;
   CGFloat                    cx;
   CGFloat                    cy;
   CGFloat                    r;
   CGFloat                    angle;
   int                        i;

   [canvas reset];
   [canvas setFontFaceUTF8String:"sans"];
   [canvas setShapeAntiAlias:YES];

   draw_background( canvas, 1.0);
   draw_title( canvas, 1.0);

   control = CGRectMake( 80.0, 220.0, 400.0, 280.0);
   clipped = CGRectMake( 640.0, 220.0, 400.0, 280.0);
   cx      = clipped.origin.x + clipped.size.width * 0.5;
   cy      = clipped.origin.y + clipped.size.height * 0.5;

   paint = [MulleGraphicsCanvasPaint linearGradientWithStart:control.origin
                                                         end:CGPointMake( control.origin.x + control.size.width,
                                                                          control.origin.y + control.size.height)];
   [paint addColorStop:0.0
                  color:rgba( 0.10, 0.85, 1.0, 1.0)];
   [paint addColorStop:1.0
                  color:rgba( 0.95, 0.15, 0.55, 1.0)];

   // control, no clip
   [canvas setFillPaint:paint];
   [canvas beginPath];
   [canvas roundRect:control
              radius:10.0];
   [canvas fill];

   // the same colors mapped onto this box, clipped to a star
   paint = [MulleGraphicsCanvasPaint linearGradientWithStart:clipped.origin
                                                         end:CGPointMake( clipped.origin.x + clipped.size.width,
                                                                          clipped.origin.y + clipped.size.height)];
   [paint addColorStop:0.0
                  color:rgba( 0.10, 0.85, 1.0, 1.0)];
   [paint addColorStop:1.0
                  color:rgba( 0.95, 0.15, 0.55, 1.0)];

   [canvas save];
   [canvas beginPath];
   for( i = 0; i < 10; i++)
   {
      angle = -M_PI / 2.0 + (CGFloat) i * (TWO_PI / 10.0);
      r     = (i & 1) ? 55.0 : 125.0;
      if( i == 0)
         [canvas moveToX:cx + cos( angle) * r
                       y:cy + sin( angle) * r];
      else
         [canvas lineToX:cx + cos( angle) * r
                       y:cy + sin( angle) * r];
   }
   [canvas closePath];
   if( g_clip_hard_mode)
      [canvas setShapeAntiAlias:NO];   // hard clip edge, restored below
   [canvas clip];

   [canvas setFillPaint:paint];
   [canvas beginPath];
   [canvas roundRect:clipped
              radius:10.0];
   [canvas fill];
   [canvas restore];

   [canvas setFontSize:14.0];
   [canvas setTextAlignUTF8String:"center"];
   [canvas setTextBaselineUTF8String:"top"];
   set_fill( canvas, 0.78, 0.86, 1.0, 1.0);
   [canvas fillTextUTF8String:"no clip"
                           x:control.origin.x + control.size.width * 0.5
                           y:control.origin.y + control.size.height + 16.0];
   [canvas fillTextUTF8String:g_clip_hard_mode ? "clip to star path, hard edges"
                                               : "clip to star path"
                           x:clipped.origin.x + clipped.size.width * 0.5
                           y:clipped.origin.y + clipped.size.height + 16.0];
}


static void   draw_frame( MulleGraphicsCanvas *canvas, CGImage *image, CGFloat t)
{
   CGFloat   mx;
   CGFloat   my;

   [canvas reset];
   [canvas setFontFaceUTF8String:"sans"];
   [canvas setShapeAntiAlias:YES];

   draw_background( canvas, t);
   draw_title( canvas, t);

   mx = CANVAS_WIDTH * 0.5 + cos( t * 1.1) * 260.0;
   my = CANVAS_HEIGHT * 0.35 + sin( t * 1.7) * 160.0;

   panel_begin( canvas, panel_rect( PANEL_X0, PANEL_Y0), "eyes");
   draw_eyes( canvas, panel_rect( PANEL_X0, PANEL_Y0), mx, my, t);
   panel_end( canvas);

   panel_begin( canvas, panel_rect( PANEL_X1, PANEL_Y0), "gradients");
   draw_gradients( canvas, panel_rect( PANEL_X1, PANEL_Y0));
   panel_end( canvas);

   panel_begin( canvas, panel_rect_height( PANEL_X2, PANEL_Y0, PANEL_HEIGHT_PATHS), "paths");
   draw_paths( canvas, panel_rect_height( PANEL_X2, PANEL_Y0, PANEL_HEIGHT_PATHS));
   panel_end( canvas);

   panel_begin( canvas, panel_rect( PANEL_X0, PANEL_Y1), "rectangles");
   draw_rectangles( canvas, panel_rect( PANEL_X0, PANEL_Y1));
   panel_end( canvas);

   panel_begin( canvas, panel_rect( PANEL_X1, PANEL_Y1), "lines and compositing");
   draw_lines( canvas, panel_rect( PANEL_X1, PANEL_Y1));
   panel_end( canvas);

   panel_begin( canvas, panel_rect_height( PANEL_X2, PANEL_Y1_TRANSFORMS, PANEL_HEIGHT_TRANSFORMS), "transforms");
   draw_transforms( canvas, panel_rect_height( PANEL_X2, PANEL_Y1_TRANSFORMS, PANEL_HEIGHT_TRANSFORMS));
   panel_end( canvas);

   panel_begin( canvas, panel_rect( PANEL_X0, PANEL_Y2), "text");
   draw_text( canvas, panel_rect( PANEL_X0, PANEL_Y2));
   panel_end( canvas);

   panel_begin( canvas, panel_rect( PANEL_X1, PANEL_Y2), "images and pixels");
   draw_images( canvas, panel_rect( PANEL_X1, PANEL_Y2), image);
   panel_end( canvas);

   panel_begin( canvas, panel_rect( PANEL_X2, PANEL_Y2), "layers and shaders");
   draw_layers( canvas, panel_rect( PANEL_X2, PANEL_Y2), t);
   panel_end( canvas);

   draw_footer( canvas, t);
}


static CGImage   *make_demo_image( CGContext *context)
{
   unsigned char   pixels[ 16 * 16 * 4];
   int             i;
   int             j;
   int             n;

   n = 0;
   for( j = 0; j < 16; j++)
      for( i = 0; i < 16; i++)
      {
         pixels[ n++] = (unsigned char) (i < 8 ? 250 : 20);
         pixels[ n++] = (unsigned char) (j < 8 ? 120 : 220);
         pixels[ n++] = (unsigned char) ((i + j) * 8);
         pixels[ n++] = 255;
      }

   return( [CGImage imageWithRGBABytes:pixels
                             bitmapSize:CGPixelSizeMake( 16.0, 16.0)
                           textureFlags:CGImageFlagNearest
                                context:context]);
}


static int   write_frames( CGContext *context, MulleGraphicsCanvas *canvas,
                           CGImage *image, int frames, char *output)
{
   char              filename[ 1024 ];
   struct CGBitmap   bitmap;
   int               frame;
   int               rc;
   CGFloat           t;

   rc = 0;
   for( frame = 0; frame < frames; frame++)
   {
      t = frames == 1 ? 1.0 : (CGFloat) frame / 24.0;

      @autoreleasepool
      {
         struct CGFrameInfo   frameInfo;

         frameInfo = CGFrameInfoFBMake( CGPixelSizeMake( CANVAS_WIDTH, CANVAS_HEIGHT),
                                        1.0, 1.0);
         [context beginRender:&frameInfo];
         if( g_draw_clip_mode)
            draw_clip_frame( canvas);
         else
            draw_frame( canvas, image, t);
         [context endRender];
      }

      bitmap = [context readFramebufferBitmap:CGPixelRectMake( 0, 0,
                                                                CANVAS_WIDTH,
                                                                CANVAS_HEIGHT)
                          framebufferBitmapType:CGFramebufferRGBABytes
                                      allocator:NULL];
      if( CGBitmapIsNull( bitmap))
      {
         fprintf( stderr, "kitchen-sink: could not read the framebuffer\n");
         return( 1);
      }

      if( frames == 1)
         snprintf( filename, sizeof( filename), "%s", output);
      else
         snprintf( filename, sizeof( filename), "frames/kitchen-sink-%03d.png", frame);

      if( CGBitmapWriteToPNGFile( bitmap, filename) != 0)
      {
         fprintf( stderr, "kitchen-sink: could not write %s\n", filename);
         CGBitmapDone( bitmap);
         return( 1);
      }
      fprintf( stderr, "kitchen-sink: wrote %s\n", filename);
      CGBitmapDone( bitmap);
   }
   return( rc);
}


int   main( int argc, char *argv[])
{
   CanvasKitchenSinkSurface   *surface;
   CGContext                  *context;
   CGImage                    *image;
   MulleGraphicsCanvas        *canvas;
   char                       *output;
   int                        frames;
   int                        i;
   int                        rc;

#if defined( DEBUG) && defined( __MULLE_OBJC__)
   mulle_objc_global_check_universe( __MULLE_OBJC_UNIVERSENAME__);
#endif

   output = "kitchen-sink.png";
   frames = 1;
   for( i = 1; i < argc; i++)
   {
      if( ! strcmp( argv[ i], "--output") && i + 1 < argc)
      {
         output = argv[ ++i];
         continue;
      }
      if( ! strcmp( argv[ i], "--frames") && i + 1 < argc)
      {
         frames = atoi( argv[ ++i]);
         if( frames < 1)
            frames = 1;
         continue;
      }
      if( ! strcmp( argv[ i], "--clip"))
      {
         g_draw_clip_mode = 1;
         continue;
      }
      if( ! strcmp( argv[ i], "--clip-hard"))
      {
         g_draw_clip_mode = 1;
         g_clip_hard_mode = 1;
         continue;
      }
      fprintf( stderr, "usage: %s [--output file.png] [--frames count] [--clip [--clip-hard]]\n", argv[ 0]);
      return( 1);
   }

   if( frames > 1)
      mkdir( "frames", 0755);

   rc = 1;
   @autoreleasepool
   {
      surface = [[[CanvasKitchenSinkSurface alloc] initWithPixelSize:CGPixelSizeMake( CANVAS_WIDTH,
                                                                                       CANVAS_HEIGHT)] autorelease];
      if( ! [surface activate])
      {
         fprintf( stderr, "kitchen-sink: could not create a GLES2 surface\n");
         return( 1);
      }

      context = [[CGContext alloc] initWithOSGraphicsContext:surface
                                             nameUTF8String:"MulleGraphicsCanvas-kitchen-sink"
                                                    shareID:1
                                                    options:UIGraphicsEdgeAntiAliasing |
                                                            UIGraphicsUseStencilStrokes];
      if( ! context)
      {
         fprintf( stderr, "kitchen-sink: could not create a render context\n");
         return( 1);
      }

      [context fontWithNameUTF8String:"sans"];
      image  = [make_demo_image( context) retain];
      canvas = [[MulleGraphicsCanvas alloc] initWithContext:context
                                                       width:CANVAS_WIDTH
                                                      height:CANVAS_HEIGHT];

      rc = write_frames( context, canvas, image, frames, output);

      [image release];
      [canvas release];
      [context release];
   }

   return( rc);
}

#else

int   main( int argc, char *argv[])
{
   (void) argc;
   (void) argv;
   fprintf( stderr, "kitchen-sink: built without mulle-aex-gl support\n");
   return( 1);
}

#endif
