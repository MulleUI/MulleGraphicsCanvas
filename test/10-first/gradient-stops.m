#import <MulleGraphicsCanvas/MulleGraphicsCanvas.h>

#include <stdio.h>
#include <math.h>


static int   failures;


static void   expect_integer( char *name, NSInteger value, NSInteger expected)
{
   if( value != expected)
   {
      printf( "%s: expected %ld, got %ld\n", name, (long) expected, (long) value);
      failures++;
   }
}


static void   expect_float( char *name, CGFloat value, CGFloat expected)
{
   if( fabsf( (float) (value - expected)) > 0.0001f)
   {
      printf( "%s: expected %g, got %g\n", name, (double) expected, (double) value);
      failures++;
   }
}


static void   expect_color( char *name, CGColor value, CGColor expected)
{
   if( ! CGColorEqualToColor( value, expected))
   {
      printf( "%s: color mismatch\n", name);
      failures++;
   }
}


int   main( int argc, char *argv[])
{
   MulleGraphicsCanvasPaint   *paint;
   CGColor                    red;
   CGColor                    green;
   CGColor                    blue;
   CGColor                    yellow;
   CGColor                    cyan;

   red    = CGColorMakeWithHexColor( 0xFF0000FF);
   green  = CGColorMakeWithHexColor( 0x00FF00FF);
   blue   = CGColorMakeWithHexColor( 0x0000FFFF);
   yellow = CGColorMakeWithHexColor( 0xFFFF00FF);
   cyan   = CGColorMakeWithHexColor( 0x00FFFFFF);

   // stops are kept sorted by offset, no matter in which order they come in
   paint = [MulleGraphicsCanvasPaint linearGradientWithStart:CGPointMake( 0.0, 0.0)
                                                         end:CGPointMake( 100.0, 0.0)];

   expect_integer( "empty count", [paint numberOfColorStops], 0);

   [paint addColorStop:0.75
                  color:yellow];
   [paint addColorStop:0.0
                  color:red];
   [paint addColorStop:1.0
                  color:blue];
   [paint addColorStop:0.5
                  color:green];
   [paint addColorStop:0.25
                  color:cyan];

   expect_integer( "count", [paint numberOfColorStops], 5);

   expect_float( "offset 0", [paint offsetOfColorStopAtIndex:0], 0.0);
   expect_float( "offset 1", [paint offsetOfColorStopAtIndex:1], 0.25);
   expect_float( "offset 2", [paint offsetOfColorStopAtIndex:2], 0.5);
   expect_float( "offset 3", [paint offsetOfColorStopAtIndex:3], 0.75);
   expect_float( "offset 4", [paint offsetOfColorStopAtIndex:4], 1.0);

   expect_color( "color 0", [paint colorOfColorStopAtIndex:0], red);
   expect_color( "color 1", [paint colorOfColorStopAtIndex:1], cyan);
   expect_color( "color 2", [paint colorOfColorStopAtIndex:2], green);
   expect_color( "color 3", [paint colorOfColorStopAtIndex:3], yellow);
   expect_color( "color 4", [paint colorOfColorStopAtIndex:4], blue);

   // the two color fallback follows the first and last stop
   expect_color( "inner color", [paint innerColor], red);
   expect_color( "outer color", [paint outerColor], blue);

   // coincident offsets keep their insertion order, which makes a hard stop
   paint = [MulleGraphicsCanvasPaint linearGradientWithStart:CGPointMake( 0.0, 0.0)
                                                         end:CGPointMake( 100.0, 0.0)];

   [paint addColorStop:0.5
                  color:red];
   [paint addColorStop:0.5
                  color:blue];

   expect_integer( "hard stop count", [paint numberOfColorStops], 2);
   expect_float( "hard stop offset 0", [paint offsetOfColorStopAtIndex:0], 0.5);
   expect_float( "hard stop offset 1", [paint offsetOfColorStopAtIndex:1], 0.5);
   expect_color( "hard stop color 0", [paint colorOfColorStopAtIndex:0], red);
   expect_color( "hard stop color 1", [paint colorOfColorStopAtIndex:1], blue);

   // radial and box paints collect stops as well, even though they can only
   // be applied as two colors for now
   paint = [MulleGraphicsCanvasPaint radialGradientWithCenter:CGPointMake( 50.0, 50.0)
                                                  innerRadius:5.0
                                                  outerRadius:50.0];

   [paint addColorStop:0.0
                  color:yellow];
   [paint addColorStop:0.5
                  color:red];
   [paint addColorStop:1.0
                  color:blue];

   expect_integer( "radial count", [paint numberOfColorStops], 3);
   expect_color( "radial inner", [paint innerColor], yellow);
   expect_color( "radial outer", [paint outerColor], blue);

   paint = [MulleGraphicsCanvasPaint boxGradientWithRect:CGRectMake( 0.0, 0.0, 100.0, 40.0)
                                            cornerRadius:4.0
                                                 feather:8.0];

   [paint addColorStop:0.0
                  color:green];
   [paint addColorStop:1.0
                  color:blue];

   expect_integer( "box count", [paint numberOfColorStops], 2);
   expect_color( "box inner", [paint innerColor], green);
   expect_color( "box outer", [paint outerColor], blue);

   if( failures)
   {
      printf( "%d failure%s\n", failures, failures == 1 ? "" : "s");
      return( 1);
   }

   printf( "gradient stops: ok\n");
   return( 0);
}
