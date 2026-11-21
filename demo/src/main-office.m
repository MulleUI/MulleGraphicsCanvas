//
//  main-office.m
//  demo
//
//  A headless software-3D cube-farm scene drawn with the Canvas 2D API.
//  Yellow pictogram figures walk in and out of cubicles along
//  a perspective floor. Rendered through aex-gl, written as PNG frames.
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

#define CANVAS_WIDTH      1280
#define CANVAS_HEIGHT     800
#define TWO_PI            (2.0 * M_PI)

#define WORLD_NEAR        0.10
#define WALL_HEIGHT       1.55
#define CUBICLE_INNER_X   4.20
#define CUBICLE_OUTER_X   9.00
#define CUBICLE_DEPTH     4.00
#define CUBICLE_BAYS      5

#define MAX_PATH_POINTS   32
#define MAX_RENDERABLES   1024

#define FIG_HIP_Y         1.05
#define FIG_NECK_Y        1.84
#define FIG_HEAD_Y        2.04
#define FIG_HEAD_R        0.20
#define FIG_HALF_HIP      0.11
#define FIG_HALF_SHOULDER 0.19
#define FIG_THIGH         0.50
#define FIG_SHIN          0.50
#define FIG_UPPER_ARM     0.44
#define FIG_FOREARM       0.40
#define WALK_CYCLE        1.40

#define FIGURE_R          1.00
#define FIGURE_G          0.82
#define FIGURE_B          0.12

typedef struct
{
   CGFloat   x;
   CGFloat   y;
   CGFloat   z;
} Vec3;


typedef struct
{
   Vec3     pos;
   Vec3     target;
   Vec3     forward;
   Vec3     right;
   Vec3     up;
   CGFloat  focal;
   int      width;
   int      height;
} Camera;


typedef struct
{
   CGFloat   x;
   CGFloat   z;
} PathPoint;


typedef struct
{
   PathPoint   points[ MAX_PATH_POINTS ];
   CGFloat     segmentLength[ MAX_PATH_POINTS ];
   int         count;
   CGFloat     length;
} Path;


typedef struct
{
   Path      *path;
   CGFloat   offset;
   CGFloat   speed;
   CGFloat   phase;
} Walker;


typedef enum
{
   RenderableFace,
   RenderableFigure,
   RenderableShadow
} RenderableKind;


typedef struct
{
   RenderableKind   kind;
   CGFloat          depth;
   Vec3             point[ 4 ];
   int              pointCount;
   CGFloat          r;
   CGFloat          g;
   CGFloat          b;
   CGFloat          a;
   int              outline;
   int              walker;
   CGFloat          distance;
} Renderable;


@interface OfficeSurface : NSObject < UIOSGraphicsContext>
{
   CGPixelSize   _pixelSize;
}

- (instancetype) initWithPixelSize:(CGPixelSize) pixelSize;
- (BOOL) activate;

@end


@implementation OfficeSurface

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


static Vec3   vec_make( CGFloat x, CGFloat y, CGFloat z)
{
   Vec3   v;

   v.x = x;
   v.y = y;
   v.z = z;
   return( v);
}


static Vec3   vec_add( Vec3 a, Vec3 b)
{
   return( vec_make( a.x + b.x, a.y + b.y, a.z + b.z));
}


static Vec3   vec_sub( Vec3 a, Vec3 b)
{
   return( vec_make( a.x - b.x, a.y - b.y, a.z - b.z));
}


static Vec3   vec_scale( Vec3 a, CGFloat s)
{
   return( vec_make( a.x * s, a.y * s, a.z * s));
}


static CGFloat   vec_dot( Vec3 a, Vec3 b)
{
   return( a.x * b.x + a.y * b.y + a.z * b.z);
}


static Vec3   vec_cross( Vec3 a, Vec3 b)
{
   return( vec_make( a.y * b.z - a.z * b.y,
                     a.z * b.x - a.x * b.z,
                     a.x * b.y - a.y * b.x));
}


static Vec3   vec_normalize( Vec3 a)
{
   CGFloat   len;

   len = sqrt( vec_dot( a, a));
   if( len <= 0.000001)
      return( vec_make( 0.0, 0.0, 0.0));
   return( vec_scale( a, 1.0 / len));
}


static void   camera_init( Camera *camera, Vec3 pos, Vec3 target,
                           CGFloat verticalFOV, int width, int height)
{
   Vec3   worldUp;

   camera->pos     = pos;
   camera->target  = target;
   camera->width   = width;
   camera->height  = height;
   camera->forward = vec_normalize( vec_sub( target, pos));

   worldUp         = vec_make( 0.0, 1.0, 0.0);
   camera->right   = vec_normalize( vec_cross( worldUp, camera->forward));
   camera->up      = vec_cross( camera->forward, camera->right);
   camera->focal   = (CGFloat) height * 0.5 / tan( verticalFOV * 0.5);
}


static int   project_point( Camera *camera, Vec3 p, Vec3 *screen,
                            CGFloat *depth)
{
   Vec3      rel;
   CGFloat   d;

   rel = vec_sub( p, camera->pos);
   d   = vec_dot( rel, camera->forward);
   if( d < WORLD_NEAR)
      return( 0);

   screen->x = (CGFloat) camera->width * 0.5
               + vec_dot( rel, camera->right) * camera->focal / d;
   screen->y = (CGFloat) camera->height * 0.5
               - vec_dot( rel, camera->up) * camera->focal / d;
   screen->z = d;
   *depth    = d;
   return( 1);
}


static void   path_init( Path *path, PathPoint *points, int count)
{
   CGFloat   dx;
   CGFloat   dz;
   CGFloat   len;
   CGFloat   total;
   int       i;
   int       j;

   if( count > MAX_PATH_POINTS)
      count = MAX_PATH_POINTS;

   path->count = count;
   total       = 0.0;
   for( i = 0; i < count; i++)
   {
      path->points[ i ] = points[ i ];

      j   = (i + 1) % count;
      dx  = points[ j ].x - points[ i ].x;
      dz  = points[ j ].z - points[ i ].z;
      len = sqrt( dx * dx + dz * dz);

      path->segmentLength[ i ] = len;
      total += len;
   }
   path->length = total;
}


static void   path_sample( Path *path, CGFloat distance, Vec3 *pos, Vec3 *dir)
{
   CGFloat   dx;
   CGFloat   dz;
   CGFloat   len;
   CGFloat   segLength;
   CGFloat   t;
   int       count;
   int       i;
   int       j;

   count = path->count;
   if( count < 1)
   {
      *pos = vec_make( 0.0, 0.0, 0.0);
      *dir = vec_make( 0.0, 0.0, 1.0);
      return;
   }

   if( path->length > 0.0)
   {
      distance = fmod( distance, path->length);
      if( distance < 0.0)
         distance += path->length;
   }
   else
      distance = 0.0;

   for( i = 0; i < count; i++)
   {
      segLength = path->segmentLength[ i ];
      if( distance <= segLength || i == count - 1)
      {
         j = (i + 1) % count;
         t = segLength > 0.0 ? distance / segLength : 0.0;

         pos->x = path->points[ i ].x
                  + (path->points[ j ].x - path->points[ i ].x) * t;
         pos->y = 0.0;
         pos->z = path->points[ i ].z
                  + (path->points[ j ].z - path->points[ i ].z) * t;

         dx  = path->points[ j ].x - path->points[ i ].x;
         dz  = path->points[ j ].z - path->points[ i ].z;
         len = sqrt( dx * dx + dz * dz);
         if( len > 0.000001)
            *dir = vec_make( dx / len, 0.0, dz / len);
         else
            *dir = vec_make( 0.0, 0.0, 1.0);
         return;
      }
      distance -= segLength;
   }

   *pos = vec_make( path->points[ 0 ].x, 0.0, path->points[ 0 ].z);
   *dir = vec_make( 0.0, 0.0, 1.0);
}


static CGFloat   brighten( CGFloat value)
{
   value += 0.16;
   if( value > 1.0)
      value = 1.0;
   return( value);
}


static void   add_face( Renderable *list, int *count, Camera *camera,
                        Vec3 *p, int n,
                        CGFloat r, CGFloat g, CGFloat b, CGFloat a,
                        int outline)
{
   Renderable   item;
   Vec3         screen;
   Vec3         center;
   Vec3         delta;
   CGFloat      sum;
   int          i;
   int          ok;

   if( *count >= MAX_RENDERABLES)
      return;

   center = vec_make( 0.0, 0.0, 0.0);
   ok     = 1;
   for( i = 0; i < n; i++)
   {
      if( ! project_point( camera, p[ i ], &screen, &sum))
      {
         ok = 0;
         break;
      }
      item.point[ i ] = screen;
      center = vec_add( center, p[ i ]);
   }
   if( ! ok)
      return;

   center  = vec_scale( center, 1.0 / (CGFloat) n);
   delta   = vec_sub( center, camera->pos);

   item.kind       = RenderableFace;
   item.depth      = sqrt( vec_dot( delta, delta));
   item.pointCount = n;
   item.r          = r;
   item.g          = g;
   item.b          = b;
   item.a          = a;
   item.outline    = outline;
   item.walker     = -1;
   item.distance   = 0.0;

   list[ *count ] = item;
   (*count)++;
}


static void   draw_face( MulleGraphicsCanvas *canvas, Renderable *item)
{
   int   i;

   [canvas beginPath];
   [canvas moveToX:item->point[ 0 ].x
                 y:item->point[ 0 ].y];
   for( i = 1; i < item->pointCount; i++)
      [canvas lineToX:item->point[ i ].x
                    y:item->point[ i ].y];
   [canvas closePath];

   set_fill( canvas, item->r, item->g, item->b, item->a);
   [canvas fill];

   if( item->outline)
   {
      set_stroke( canvas, brighten( item->r), brighten( item->g),
                  brighten( item->b), 0.55);
      [canvas setLineWidth:1.0];
      [canvas stroke];
   }
}


static void   fill_world_quad( MulleGraphicsCanvas *canvas, Camera *camera,
                               Vec3 a, Vec3 b, Vec3 c, Vec3 d,
                               CGFloat r, CGFloat g, CGFloat bl, CGFloat al,
                               int outline)
{
   Vec3      p[ 4 ];
   Vec3      screen;
   CGFloat   depth;
   int       i;
   int       ok;

   p[ 0 ] = a;
   p[ 1 ] = b;
   p[ 2 ] = c;
   p[ 3 ] = d;

   ok = 1;
   for( i = 0; i < 4; i++)
   {
      if( ! project_point( camera, p[ i ], &screen, &depth))
      {
         ok = 0;
         break;
      }
      p[ i ] = screen;
   }
   if( ! ok)
      return;

   [canvas beginPath];
   [canvas moveToX:p[ 0 ].x
                 y:p[ 0 ].y];
   for( i = 1; i < 4; i++)
      [canvas lineToX:p[ i ].x
                    y:p[ i ].y];
   [canvas closePath];
   set_fill( canvas, r, g, bl, al);
   [canvas fill];

   if( outline)
   {
      set_stroke( canvas, brighten( r), brighten( g), brighten( bl), 0.55);
      [canvas setLineWidth:1.0];
      [canvas stroke];
   }
}


static void   draw_world_line( MulleGraphicsCanvas *canvas, Camera *camera,
                               Vec3 a, Vec3 b, CGFloat r, CGFloat g,
                               CGFloat bl, CGFloat al, CGFloat width)
{
   Vec3      sa;
   Vec3      sb;
   CGFloat   da;
   CGFloat   db;

   if( ! project_point( camera, a, &sa, &da))
      return;
   if( ! project_point( camera, b, &sb, &db))
      return;

   [canvas beginPath];
   [canvas moveToX:sa.x
                 y:sa.y];
   [canvas lineToX:sb.x
                 y:sb.y];
   set_stroke( canvas, r, g, bl, al);
   [canvas setLineWidth:width];
   [canvas stroke];
}


static void   draw_background( MulleGraphicsCanvas *canvas, CGFloat t)
{
   MulleGraphicsCanvasPaint   *paint;

   paint = [MulleGraphicsCanvasPaint linearGradientWithStart:CGPointMake( 0.0, 0.0)
                                                         end:CGPointMake( 0.0, CANVAS_HEIGHT)];
   [paint addColorStop:0.0
                  color:rgba( 0.012, 0.030, 0.045, 1.0)];
   [paint addColorStop:0.55
                  color:rgba( 0.020, 0.065, 0.075, 1.0)];
   [paint addColorStop:1.0
                  color:rgba( 0.010, 0.040, 0.045, 1.0)];
   [canvas setFillPaint:paint];
   [canvas fillRect:CGRectMake( 0.0, 0.0, CANVAS_WIDTH, CANVAS_HEIGHT)];

   paint = [MulleGraphicsCanvasPaint radialGradientWithCenter:CGPointMake( CANVAS_WIDTH * 0.5,
                                                                           CANVAS_HEIGHT * 0.50)
                                                     innerRadius:30.0
                                                     outerRadius:640.0];
   [paint addColorStop:0.0
                  color:rgba( 0.20, 0.58, 0.55, 0.17 + 0.02 * sin( t * 0.6))];
   [paint addColorStop:1.0
                  color:rgba( 0.0, 0.0, 0.0, 0.0)];
   [canvas setFillPaint:paint];
   [canvas fillRect:CGRectMake( 0.0, 0.0, CANVAS_WIDTH, CANVAS_HEIGHT)];
}


static void   draw_floor( MulleGraphicsCanvas *canvas, Camera *camera)
{
   CGFloat   x;
   CGFloat   z;

   fill_world_quad( canvas, camera,
                    vec_make( -10.0, 0.0, -6.0),
                    vec_make(  10.0, 0.0, -6.0),
                    vec_make(  10.0, 0.0, 23.0),
                    vec_make( -10.0, 0.0, 23.0),
                    0.035, 0.105, 0.110, 1.0, 1);

   [canvas setLineCapUTF8String:"butt"];
   for( x = -8.0; x <= 8.0; x += 2.0)
      draw_world_line( canvas, camera,
                       vec_make( x, 0.01, -6.0),
                       vec_make( x, 0.01, 23.0),
                       0.24, 0.62, 0.60, 0.10, 1.0);
   for( z = 0.0; z <= 22.0; z += 2.0)
      draw_world_line( canvas, camera,
                       vec_make( -10.0, 0.01, z),
                       vec_make(  10.0, 0.01, z),
                       0.24, 0.62, 0.60, 0.10, 1.0);
}


static void   draw_exit_door( MulleGraphicsCanvas *canvas, Camera *camera)
{
   fill_world_quad( canvas, camera,
                    vec_make( -3.0, 0.0, 23.08),
                    vec_make(  3.0, 0.0, 23.08),
                    vec_make(  3.0, 3.9, 23.08),
                    vec_make( -3.0, 3.9, 23.08),
                    0.10, 0.52, 0.46, 0.08, 0);

   draw_world_line( canvas, camera,
                    vec_make( -10.0, 0.0, 23.0),
                    vec_make(  10.0, 0.0, 23.0),
                    0.20, 0.55, 0.52, 0.20, 1.0);

   fill_world_quad( canvas, camera,
                    vec_make( -1.5, 0.0, 22.99),
                    vec_make(  1.5, 0.0, 22.99),
                    vec_make(  1.5, 2.8, 22.99),
                    vec_make( -1.5, 2.8, 22.99),
                    0.015, 0.075, 0.075, 1.0, 0);

   [canvas setLineCapUTF8String:"round"];
   draw_world_line( canvas, camera,
                    vec_make( -1.5, 0.0, 22.98),
                    vec_make( -1.5, 2.8, 22.98),
                    0.28, 0.82, 0.74, 0.75, 2.5);
   draw_world_line( canvas, camera,
                    vec_make(  1.5, 0.0, 22.98),
                    vec_make(  1.5, 2.8, 22.98),
                    0.28, 0.82, 0.74, 0.75, 2.5);
   draw_world_line( canvas, camera,
                    vec_make( -1.5, 2.8, 22.98),
                    vec_make(  1.5, 2.8, 22.98),
                    0.28, 0.82, 0.74, 0.75, 2.5);
}


static void   draw_light_strips( MulleGraphicsCanvas *canvas, Camera *camera)
{
   CGFloat   x;
   int       i;

   for( i = -1; i <= 1; i += 2)
   {
      x = 2.6 * (CGFloat) i;

      fill_world_quad( canvas, camera,
                       vec_make( x - 0.36, 3.30, -6.0),
                       vec_make( x + 0.36, 3.30, -6.0),
                       vec_make( x + 0.36, 3.30, 22.0),
                       vec_make( x - 0.36, 3.30, 22.0),
                       0.10, 0.40, 0.37, 0.04, 0);

      fill_world_quad( canvas, camera,
                       vec_make( x - 0.075, 3.30, -6.0),
                       vec_make( x + 0.075, 3.30, -6.0),
                       vec_make( x + 0.075, 3.30, 22.0),
                       vec_make( x - 0.075, 3.30, 22.0),
                       0.55, 0.86, 0.80, 0.36, 0);
   }
}


static void   draw_polyline( MulleGraphicsCanvas *canvas, Camera *camera,
                             Vec3 *p, int n, CGFloat width,
                             CGFloat r, CGFloat g, CGFloat b)
{
   Vec3      screen[ 8 ];
   CGFloat   depth;
   int       i;
   int       ok;

   if( n > 8)
      n = 8;

   ok = 1;
   for( i = 0; i < n; i++)
   {
      if( ! project_point( camera, p[ i ], &screen[ i ], &depth))
      {
         ok = 0;
         break;
      }
   }
   if( ! ok)
      return;

   [canvas beginPath];
   [canvas moveToX:screen[ 0 ].x
                 y:screen[ 0 ].y];
   for( i = 1; i < n; i++)
      [canvas lineToX:screen[ i ].x
                    y:screen[ i ].y];

   set_stroke( canvas, r, g, b, 0.14);
   [canvas setLineWidth:width * 2.7];
   [canvas stroke];

   set_stroke( canvas, r, g, b, 1.0);
   [canvas setLineWidth:width];
   [canvas stroke];
}


static void   draw_head( MulleGraphicsCanvas *canvas, Camera *camera,
                         Vec3 center, CGFloat r, CGFloat g, CGFloat b)
{
   Vec3      screen;
   CGFloat   depth;
   CGFloat   radius;

   if( ! project_point( camera, center, &screen, &depth))
      return;

   radius = FIG_HEAD_R * camera->focal / depth;

   set_fill( canvas, r, g, b, 0.16);
   [canvas beginPath];
   [canvas circleX:screen.x
                y:screen.y
           radius:radius * 1.6];
   [canvas fill];

   set_fill( canvas, r, g, b, 1.0);
   [canvas beginPath];
   [canvas circleX:screen.x
                y:screen.y
           radius:radius];
   [canvas fill];
}


static void   draw_leg( MulleGraphicsCanvas *canvas, Camera *camera,
                        Vec3 hip, Vec3 forward, CGFloat legPhase, CGFloat width)
{
   CGFloat   shinAngle;
   CGFloat   thighAngle;
   Vec3      foot;
   Vec3      knee;
   Vec3      points[ 4 ];
   Vec3      toe;

   thighAngle = 0.55 * sin( legPhase);
   shinAngle  = thighAngle - 0.18
                - 0.40 * (0.5 + 0.5 * sin( legPhase + 1.2));

   knee = vec_make( hip.x + forward.x * sin( thighAngle) * FIG_THIGH,
                    hip.y - cos( thighAngle) * FIG_THIGH,
                    hip.z + forward.z * sin( thighAngle) * FIG_THIGH);
   foot = vec_make( knee.x + forward.x * sin( shinAngle) * FIG_SHIN,
                    knee.y - cos( shinAngle) * FIG_SHIN,
                    knee.z + forward.z * sin( shinAngle) * FIG_SHIN);
   toe  = vec_make( foot.x + forward.x * 0.15,
                    foot.y + 0.01,
                    foot.z + forward.z * 0.15);

   points[ 0 ] = hip;
   points[ 1 ] = knee;
   points[ 2 ] = foot;
   points[ 3 ] = toe;

   draw_polyline( canvas, camera, points, 4, width,
                  FIGURE_R, FIGURE_G, FIGURE_B);
}


static void   draw_arm( MulleGraphicsCanvas *canvas, Camera *camera,
                        Vec3 shoulder, Vec3 forward, CGFloat legPhase,
                        CGFloat width)
{
   CGFloat   foreAngle;
   CGFloat   upperAngle;
   Vec3      elbow;
   Vec3      hand;
   Vec3      points[ 3 ];

   upperAngle = -0.55 * sin( legPhase);
   foreAngle  = upperAngle + 0.28;

   elbow = vec_make( shoulder.x + forward.x * sin( upperAngle) * FIG_UPPER_ARM,
                     shoulder.y - cos( upperAngle) * FIG_UPPER_ARM,
                     shoulder.z + forward.z * sin( upperAngle) * FIG_UPPER_ARM);
   hand  = vec_make( elbow.x + forward.x * sin( foreAngle) * FIG_FOREARM,
                     elbow.y - cos( foreAngle) * FIG_FOREARM,
                     elbow.z + forward.z * sin( foreAngle) * FIG_FOREARM);

   points[ 0 ] = shoulder;
   points[ 1 ] = elbow;
   points[ 2 ] = hand;

   draw_polyline( canvas, camera, points, 3, width * 0.9,
                  FIGURE_R, FIGURE_G, FIGURE_B);
}


static void   draw_walker( MulleGraphicsCanvas *canvas, Camera *camera,
                           Walker *walker, CGFloat distance)
{
   Vec3      dir;
   Vec3      forward;
   Vec3      headCenter;
   Vec3      hip;
   Vec3      hipL;
   Vec3      hipR;
   Vec3      neck;
   Vec3      pos;
   Vec3      right;
   Vec3      screen;
   Vec3      shoulderL;
   Vec3      shoulderR;
   Vec3      torso[ 2 ];
   CGFloat   depth;
   CGFloat   depthL;
   CGFloat   depthR;
   CGFloat   phase;
   CGFloat   width;
   int       nearSide;

   path_sample( walker->path, distance, &pos, &dir);
   forward = vec_make( dir.x, 0.0, dir.z);
   right   = vec_make( forward.z, 0.0, -forward.x);

   hip        = vec_make( pos.x, FIG_HIP_Y, pos.z);
   neck       = vec_make( pos.x, FIG_NECK_Y, pos.z);
   headCenter = vec_make( pos.x, FIG_HEAD_Y, pos.z);

   hipL = vec_add( hip, vec_scale( right, -FIG_HALF_HIP));
   hipR = vec_add( hip, vec_scale( right,  FIG_HALF_HIP));

   shoulderL = vec_add( neck, vec_scale( right, -FIG_HALF_SHOULDER));
   shoulderR = vec_add( neck, vec_scale( right,  FIG_HALF_SHOULDER));

   if( ! project_point( camera, hip, &screen, &depth))
      return;
   if( ! project_point( camera, hipL, &screen, &depthL))
      return;
   if( ! project_point( camera, hipR, &screen, &depthR))
      return;

   nearSide = depthL <= depthR ? -1 : 1;

   phase = distance * (TWO_PI / WALK_CYCLE) + walker->phase;
   width = 0.085 * camera->focal / depth;
   if( width < 1.2)
      width = 1.2;

   [canvas setLineCapUTF8String:"round"];
   [canvas setLineJoinUTF8String:"round"];

   torso[ 0 ] = hip;
   torso[ 1 ] = neck;

   if( nearSide < 0)
   {
      draw_leg( canvas, camera, hipR, forward, phase + M_PI, width);
      draw_arm( canvas, camera, shoulderR, forward, phase + M_PI, width);
      draw_polyline( canvas, camera, torso, 2, width * 1.25,
                     FIGURE_R, FIGURE_G, FIGURE_B);
      draw_leg( canvas, camera, hipL, forward, phase, width);
      draw_arm( canvas, camera, shoulderL, forward, phase, width);
   }
   else
   {
      draw_leg( canvas, camera, hipL, forward, phase, width);
      draw_arm( canvas, camera, shoulderL, forward, phase, width);
      draw_polyline( canvas, camera, torso, 2, width * 1.25,
                     FIGURE_R, FIGURE_G, FIGURE_B);
      draw_leg( canvas, camera, hipR, forward, phase + M_PI, width);
      draw_arm( canvas, camera, shoulderR, forward, phase + M_PI, width);
   }

   draw_head( canvas, camera, headCenter, FIGURE_R, FIGURE_G, FIGURE_B);
}


static void   draw_shadow( MulleGraphicsCanvas *canvas, Camera *camera,
                           Walker *walker, CGFloat distance)
{
   Vec3      dir;
   Vec3      pos;
   Vec3      screen;
   CGFloat   depth;
   CGFloat   rx;
   CGFloat   ry;

   path_sample( walker->path, distance, &pos, &dir);
   if( ! project_point( camera, pos, &screen, &depth))
      return;

   rx = 0.48 * camera->focal / depth;
   ry = 0.16 * camera->focal / depth;

   set_fill( canvas, 0.0, 0.0, 0.0, 0.28);
   [canvas beginPath];
   [canvas ellipseX:screen.x
                 y:screen.y
                rx:rx
                ry:ry];
   [canvas fill];
}


static void   build_architecture( Renderable *list, int *count, Camera *camera)
{
   CGFloat   sign;
   CGFloat   z0;
   CGFloat   z1;
   Vec3      p[ 4 ];
   int       bay;
   int       side;

   for( side = -1; side <= 1; side += 2)
   {
      sign = (CGFloat) side;

      for( bay = 0; bay < CUBICLE_BAYS; bay++)
      {
         z0 = (CGFloat) bay * CUBICLE_DEPTH;
         z1 = z0 + CUBICLE_DEPTH;

         p[ 0 ] = vec_make( sign * CUBICLE_OUTER_X, 0.0, z0);
         p[ 1 ] = vec_make( sign * CUBICLE_OUTER_X, 0.0, z1);
         p[ 2 ] = vec_make( sign * CUBICLE_OUTER_X, WALL_HEIGHT, z1);
         p[ 3 ] = vec_make( sign * CUBICLE_OUTER_X, WALL_HEIGHT, z0);
         add_face( list, count, camera, p, 4,
                   0.085, 0.200, 0.205, 1.0, 1);
      }

      for( bay = 0; bay <= CUBICLE_BAYS; bay++)
      {
         z0 = (CGFloat) bay * CUBICLE_DEPTH;

         p[ 0 ] = vec_make( sign * CUBICLE_INNER_X, 0.0, z0);
         p[ 1 ] = vec_make( sign * CUBICLE_OUTER_X, 0.0, z0);
         p[ 2 ] = vec_make( sign * CUBICLE_OUTER_X, WALL_HEIGHT, z0);
         p[ 3 ] = vec_make( sign * CUBICLE_INNER_X, WALL_HEIGHT, z0);
         add_face( list, count, camera, p, 4,
                   0.100, 0.225, 0.230, 1.0, 1);
      }
   }
}


static int   build_scene( Renderable *list, Camera *camera,
                          Walker *walkers, int walkerCount, CGFloat t)
{
   Vec3      dir;
   Vec3      hip;
   Vec3      pos;
   Vec3      rel;
   Vec3      screen;
   CGFloat   depth;
   CGFloat   distance;
   int       i;
   int       n;

   n = 0;
   build_architecture( list, &n, camera);

   for( i = 0; i < walkerCount; i++)
   {
      distance = walkers[ i ].offset + walkers[ i ].speed * t;
      path_sample( walkers[ i ].path, distance, &pos, &dir);
      hip = vec_make( pos.x, FIG_HIP_Y, pos.z);
      if( ! project_point( camera, hip, &screen, &depth))
         continue;

      rel = vec_sub( hip, camera->pos);
      depth = sqrt( vec_dot( rel, rel));

      if( n < MAX_RENDERABLES)
      {
         list[ n ].kind       = RenderableShadow;
         list[ n ].depth      = depth + 0.03;
         list[ n ].pointCount = 0;
         list[ n ].walker     = i;
         list[ n ].distance   = distance;
         n++;
      }
      if( n < MAX_RENDERABLES)
      {
         list[ n ].kind       = RenderableFigure;
         list[ n ].depth      = depth;
         list[ n ].pointCount = 0;
         list[ n ].walker     = i;
         list[ n ].distance   = distance;
         n++;
      }
   }
   return( n);
}


static int   compare_renderables( const void *a, const void *b)
{
   const Renderable   *ra;
   const Renderable   *rb;

   ra = a;
   rb = b;
   if( ra->depth < rb->depth)
      return( 1);
   if( ra->depth > rb->depth)
      return( -1);
   return( 0);
}


static void   draw_hud( MulleGraphicsCanvas *canvas, CGFloat t)
{
   char   buffer[ 64 ];

   [canvas setFontFaceUTF8String:"sans"];
   [canvas setTextAlignUTF8String:"left"];
   [canvas setTextBaselineUTF8String:"top"];
   [canvas setTextLetterSpacing:3.0];
   [canvas setFontSize:21.0];
   set_fill( canvas, 0.98, 0.82, 0.16, 1.0);
   [canvas fillTextUTF8String:"OFFICE SYSTEMS"
                           x:40.0
                           y:28.0];

   [canvas setTextLetterSpacing:1.2];
   [canvas setFontSize:12.0];
   set_fill( canvas, 0.46, 0.78, 0.76, 1.0);
   [canvas fillTextUTF8String:"employee circulation study"
                           x:42.0
                           y:58.0];

   snprintf( buffer, sizeof( buffer), "t = %5.2f s", t);
   [canvas setTextAlignUTF8String:"right"];
   [canvas setTextBaselineUTF8String:"bottom"];
   [canvas setTextLetterSpacing:0.5];
   [canvas setFontSize:11.0];
   set_fill( canvas, 0.36, 0.60, 0.60, 1.0);
   [canvas fillTextUTF8String:buffer
                           x:CANVAS_WIDTH - 28.0
                           y:CANVAS_HEIGHT - 14.0];
}


static void   draw_frame( MulleGraphicsCanvas *canvas, Camera *camera,
                          Walker *walkers, int walkerCount, CGFloat t)
{
   static Renderable   list[ MAX_RENDERABLES ];
   int                 i;
   int                 n;

   [canvas reset];
   [canvas setFontFaceUTF8String:"sans"];
   [canvas setShapeAntiAlias:YES];

   draw_background( canvas, t);
   draw_floor( canvas, camera);
   draw_exit_door( canvas, camera);
   draw_light_strips( canvas, camera);

   n = build_scene( list, camera, walkers, walkerCount, t);
   qsort( list, n, sizeof( Renderable), compare_renderables);

   for( i = 0; i < n; i++)
   {
      switch( list[ i ].kind)
      {
      case RenderableFace :
         draw_face( canvas, &list[ i ]);
         break;
      case RenderableFigure :
         draw_walker( canvas, camera,
                      &walkers[ list[ i ].walker], list[ i ].distance);
         break;
      case RenderableShadow :
         draw_shadow( canvas, camera,
                      &walkers[ list[ i ].walker], list[ i ].distance);
         break;
      }
   }

   draw_hud( canvas, t);
}


static int   init_walkers( Walker *walkers)
{
   static Path       paths[ 5 ];
   static PathPoint  routeA[] =
   {
      { -5.8, 2.0 }, { -4.0, 2.0 }, { -1.3, 2.0 }, { -1.3, 10.0 },
      { -4.0, 10.0 }, { -5.8, 10.0 },
      { -4.0, 10.0 }, { -1.3, 10.0 }, { -1.3, 2.0 }, { -4.0, 2.0 }
   };
   static PathPoint  routeB[] =
   {
      { 5.8, 6.0 }, { 4.0, 6.0 }, { 1.3, 6.0 }, { 1.3, 14.0 },
      { 4.0, 14.0 }, { 5.8, 14.0 },
      { 4.0, 14.0 }, { 1.3, 14.0 }, { 1.3, 6.0 }, { 4.0, 6.0 }
   };
   static PathPoint  routeC[] =
   {
      { -5.8, 2.0 }, { -4.0, 2.0 }, { -1.3, 2.0 }, { 1.3, 6.0 },
      { 4.0, 12.0 }, { 5.8, 14.0 },
      { 4.0, 12.0 }, { 1.3, 6.0 }, { -1.3, 2.0 }, { -4.0, 2.0 }
   };
   static PathPoint  routeD[] =
   {
      { -1.4, 3.0 }, { -1.4, 17.0 }, { 1.4, 19.0 }, { 1.4, 3.0 }
   };
   static PathPoint  routeE[] =
   {
      { 5.8, 18.0 }, { 4.0, 18.0 }, { 1.3, 18.0 }, { 1.3, 10.0 },
      { 4.0, 10.0 }, { 5.8, 10.0 },
      { 4.0, 10.0 }, { 1.3, 10.0 }, { 1.3, 18.0 }, { 4.0, 18.0 }
   };

   path_init( &paths[ 0 ], routeA, sizeof( routeA) / sizeof( routeA[ 0 ]));
   path_init( &paths[ 1 ], routeB, sizeof( routeB) / sizeof( routeB[ 0 ]));
   path_init( &paths[ 2 ], routeC, sizeof( routeC) / sizeof( routeC[ 0 ]));
   path_init( &paths[ 3 ], routeD, sizeof( routeD) / sizeof( routeD[ 0 ]));
   path_init( &paths[ 4 ], routeE, sizeof( routeE) / sizeof( routeE[ 0 ]));

   walkers[ 0 ].path   = &paths[ 0 ];
   walkers[ 0 ].offset = 0.0;
   walkers[ 0 ].speed  = 1.15;
   walkers[ 0 ].phase  = 0.0;

   walkers[ 1 ].path   = &paths[ 1 ];
   walkers[ 1 ].offset = 5.0;
   walkers[ 1 ].speed  = 1.30;
   walkers[ 1 ].phase  = 1.7;

   walkers[ 2 ].path   = &paths[ 2 ];
   walkers[ 2 ].offset = 2.0;
   walkers[ 2 ].speed  = 1.10;
   walkers[ 2 ].phase  = 3.1;

   walkers[ 3 ].path   = &paths[ 3 ];
   walkers[ 3 ].offset = 7.5;
   walkers[ 3 ].speed  = 1.45;
   walkers[ 3 ].phase  = 4.6;

   walkers[ 4 ].path   = &paths[ 4 ];
   walkers[ 4 ].offset = 11.0;
   walkers[ 4 ].speed  = 1.20;
   walkers[ 4 ].phase  = 0.9;

   return( 5);
}


static int   write_frames( CGContext *context, MulleGraphicsCanvas *canvas,
                           Camera *camera, Walker *walkers, int walkerCount,
                           int frames, CGFloat singleTime, char *output)
{
   char              filename[ 1024 ];
   struct CGBitmap   bitmap;
   int               frame;
   int               rc;
   CGFloat           t;

   rc = 0;
   for( frame = 0; frame < frames; frame++)
   {
      t = frames == 1 ? singleTime : (CGFloat) frame / 24.0;

      @autoreleasepool
      {
         struct CGFrameInfo   frameInfo;

         frameInfo = CGFrameInfoFBMake( CGPixelSizeMake( CANVAS_WIDTH, CANVAS_HEIGHT),
                                        1.0, 1.0);
         [context beginRender:&frameInfo];
         draw_frame( canvas, camera, walkers, walkerCount, t);
         [context endRender];
      }

      bitmap = [context readFramebufferBitmap:CGPixelRectMake( 0, 0,
                                                                CANVAS_WIDTH,
                                                                CANVAS_HEIGHT)
                          framebufferBitmapType:CGFramebufferRGBABytes
                                      allocator:NULL];
      if( CGBitmapIsNull( bitmap))
      {
         fprintf( stderr, "office: could not read the framebuffer\n");
         return( 1);
      }

      if( frames == 1)
         snprintf( filename, sizeof( filename), "%s", output);
      else
         snprintf( filename, sizeof( filename), "frames/office-%03d.png", frame);

      if( CGBitmapWriteToPNGFile( bitmap, filename) != 0)
      {
         fprintf( stderr, "office: could not write %s\n", filename);
         CGBitmapDone( bitmap);
         return( 1);
      }
      fprintf( stderr, "office: wrote %s\n", filename);
      CGBitmapDone( bitmap);
   }
   return( rc);
}


int   main( int argc, char *argv[])
{
   OfficeSurface            *surface;
   CGContext                *context;
   MulleGraphicsCanvas      *canvas;
   Camera                   camera;
   Walker                   walkers[ 5 ];
   char                     *output;
   CGFloat                  singleTime;
   int                      frames;
   int                      i;
   int                      rc;
   int                      walkerCount;

#if defined( DEBUG) && defined( __MULLE_OBJC__)
   mulle_objc_global_check_universe( __MULLE_OBJC_UNIVERSENAME__);
#endif

   output     = "office.png";
   frames     = 1;
   singleTime = 1.0;
   for( i = 1; i < argc; i++)
   {
      if( ! strcmp( argv[ i ], "--output") && i + 1 < argc)
      {
         output = argv[ ++i ];
         continue;
      }
      if( ! strcmp( argv[ i ], "--frames") && i + 1 < argc)
      {
         frames = atoi( argv[ ++i ]);
         if( frames < 1)
            frames = 1;
         continue;
      }
      if( (! strcmp( argv[ i ], "--time") || ! strcmp( argv[ i ], "-t")) && i + 1 < argc)
      {
         singleTime = (CGFloat) atof( argv[ ++i ]);
         continue;
      }
      fprintf( stderr, "usage: %s [--output file.png] [--frames count] [-t|--time seconds]\n", argv[ 0 ]);
      return( 1);
   }

   if( frames > 1)
      mkdir( "frames", 0755);

   camera_init( &camera,
                vec_make( 0.0, 2.4, -7.5),
                vec_make( 0.0, 1.3, 6.0),
                52.0 * M_PI / 180.0,
                CANVAS_WIDTH,
                CANVAS_HEIGHT);
   walkerCount = init_walkers( walkers);

   rc = 1;
   @autoreleasepool
   {
      surface = [[[OfficeSurface alloc] initWithPixelSize:CGPixelSizeMake( CANVAS_WIDTH,
                                                                            CANVAS_HEIGHT)] autorelease];
      if( ! [surface activate])
      {
         fprintf( stderr, "office: could not create a GLES2 surface\n");
         return( 1);
      }

      context = [[CGContext alloc] initWithOSGraphicsContext:surface
                                             nameUTF8String:"MulleGraphicsCanvas-office"
                                                    shareID:1
                                                    options:UIGraphicsEdgeAntiAliasing |
                                                            UIGraphicsUseStencilStrokes];
      if( ! context)
      {
         fprintf( stderr, "office: could not create a render context\n");
         return( 1);
      }

      canvas = [[MulleGraphicsCanvas alloc] initWithContext:context
                                                       width:CANVAS_WIDTH
                                                      height:CANVAS_HEIGHT];

      rc = write_frames( context, canvas, &camera, walkers, walkerCount,
                         frames, singleTime, output);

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
   fprintf( stderr, "office: built without mulle-aex-gl support\n");
   return( 1);
}

#endif
