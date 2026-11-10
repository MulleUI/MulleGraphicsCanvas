//
//  MulleGraphicsCanvasPath.h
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

@class MulleGraphicsCanvasPath;

struct CGPath;


//
// Design note: this wraps the C struct CGPath in an Objective-C object instead
// of subclassing a path class. CGPath is a float-array geometry value in
// mulle-path, not an Objective-C class. The wrapper gives the JS bridge a
// stable Objective-C lifetime and Canvas-oriented convenience methods while
// the path itself stays usable by the C drawing and hit-testing APIs.
//
@interface MulleGraphicsCanvasPath : NSObject
{
   struct CGPath   *_path;
}

+ (instancetype) path;
+ (instancetype) pathWithSVGString:(char *) s;

- (struct CGPath *) path;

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
- (void) arcToX1:(CGFloat) x1
              y1:(CGFloat) y1
              x2:(CGFloat) x2
              y2:(CGFloat) y2
          radius:(CGFloat) radius;
- (void) rect:(CGRect) rect;
- (void) roundRectVarying:(CGRect) rect
                 topLeft:(CGFloat) topLeft
                topRight:(CGFloat) topRight
             bottomRight:(CGFloat) bottomRight
              bottomLeft:(CGFloat) bottomLeft;
- (void) arcX:(CGFloat) x
            y:(CGFloat) y
       radius:(CGFloat) radius
   startAngle:(CGFloat) startAngle
     endAngle:(CGFloat) endAngle
counterClockwise:(BOOL) counterClockwise;
- (void) ellipseX:(CGFloat) x
                y:(CGFloat) y
               rx:(CGFloat) rx
               ry:(CGFloat) ry
         rotation:(CGFloat) rotation
       startAngle:(CGFloat) startAngle
         endAngle:(CGFloat) endAngle
 counterClockwise:(BOOL) counterClockwise;
- (void) closePath;

- (void) addPath:(MulleGraphicsCanvasPath *) path
       transform:(CGAffineTransform) transform;

@end
