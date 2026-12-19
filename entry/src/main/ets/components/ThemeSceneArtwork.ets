import { ThemePageBackdrop } from '../model/ThemeDocument';
import { WinterArtwork } from './WinterArtwork';

@ComponentV2
export struct ThemeSceneArtwork {
  @Require @Param backdrop: ThemePageBackdrop;
  @Require @Param artHeight: number;

  build() {
    if (this.backdrop.winterScene) {
      WinterArtwork({ scene: this.backdrop.winterScene, source: this.backdrop.layerCenter, artHeight: this.artHeight })
    } else {
      this.layers()
    }
  }

  @Builder
  layers() {
    Row() {
      Row() {
        if (this.backdrop.layerLeft) {
          Image(this.backdrop.layerLeft).width('23%').height('94%').objectFit(ImageFit.Contain)
        }
        if (this.backdrop.layerCenter) {
          Image(this.backdrop.layerCenter).layoutWeight(1).height('94%').objectFit(ImageFit.Contain)
            .alignSelf(ItemAlign.Center)
        }
        if (this.backdrop.layerRight) {
          Image(this.backdrop.layerRight).width('23%').height('78%').objectFit(ImageFit.Contain)
        }
      }.width('100%').constraintSize({ maxWidth: this.artHeight * 3.4 }).height('100%')
      .alignItems(VerticalAlign.Bottom).justifyContent(FlexAlign.SpaceBetween)
    }.width('100%').height(this.artHeight).padding({ left: 6, right: 6, bottom: 6 })
    .justifyContent(FlexAlign.Center).hitTestBehavior(HitTestMode.None).accessibilityLevel('no')
  }
}

@ComponentV2
export struct ThemeAvatarArtwork {
  @Require @Param backdrop: ThemePageBackdrop;
  @BuilderParam avatar: () => void;

  build() {
    Stack() {
      this.avatar()
      if (this.backdrop.layerFrame) {
        Image(this.backdrop.layerFrame).width(66).height(66).objectFit(ImageFit.Contain)
          .hitTestBehavior(HitTestMode.None)
      }
      if (this.backdrop.layerAvatar) {
        Image(this.backdrop.layerAvatar).width(46).height(32).objectFit(ImageFit.Contain)
          .translate({ x: -9, y: -23 }).rotate({ angle: -16 }).hitTestBehavior(HitTestMode.None)
      }
    }.width(56).height(56).clip(false)
  }
}
