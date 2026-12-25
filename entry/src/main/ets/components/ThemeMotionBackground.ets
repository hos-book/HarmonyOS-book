import { AnimatedDrawableDescriptor } from '@kit.ArkUI';
import { fileUri } from '@kit.CoreFileKit';
import { AppAppearance } from '../model/AppAppearance';
import { motionBackgroundExtension } from '../model/AppBackground';
import { PlatformCompat } from '../utils/PlatformCompat';

@ComponentV2
struct ThemeLoopingGif {
  @Require @Param source: string;
  @Local drawable: AnimatedDrawableDescriptor | undefined = undefined;

  aboutToAppear(): void {
    if (PlatformCompat.supports(21)) {
      this.drawable = new AnimatedDrawableDescriptor(this.source, { iterations: -1 });
    }
  }

  build() {
    Image(this.drawable ?? this.source)
      .width('100%').height('100%').objectFit(ImageFit.Cover)
  }
}

@ComponentV2
export struct ThemeMotionBackground {
  @Require @Param source: string;
  @Param active: boolean = true;
  @Param zoom: number = 100;
  @Param focusX: number = 50;
  @Param focusY: number = 50;
  @Param blurRadius: number = 0;
  @Local appearance: AppAppearance = AppAppearance.current;
  @Local visible: boolean = false;

  private mediaUri(source: string): string {
    return source.startsWith('file:///') ? fileUri.getUriFromPath(source.substring(7)) : source;
  }

  @Builder
  private playback(source: string) {
    if (motionBackgroundExtension(source) === '.mp4') {
      Video({ src: this.mediaUri(source) })
        .width('100%').height('100%').objectFit(ImageFit.Cover)
        .controls(false).muted(true).loop(true).autoPlay(true)
    } else {
      ThemeLoopingGif({ source: this.mediaUri(source) })
    }
  }

  build() {
    Stack() {
      if (this.active && this.visible && this.appearance.foreground) {
        ForEach([this.source], (source: string) => {
          Stack() {
            this.playback(source)
          }.width('100%').height('100%').blur(this.blurRadius)
            .scale({ x: this.zoom / 100, y: this.zoom / 100,
              centerX: `${this.focusX}%`, centerY: `${this.focusY}%` })
        }, (source: string): string => source)
      }
    }.width('100%').height('100%').clip(true)
      .hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
      .onVisibleAreaChange([0, 1], (visible: boolean, ratio: number): void => {
        this.visible = visible && ratio > 0;
      })
  }
}
