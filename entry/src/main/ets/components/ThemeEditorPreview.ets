import { AppThemeBundle } from '../model/AppThemeBundle';
import { AppTheme } from '../theme/Theme';
import { AppAppearance } from '../model/AppAppearance';
import { ThemeIconRole, ThemeButtonRole, THEME_BUTTON_ROLES } from '../model/AppThemeVisual';
import { ThemePageBackdrop } from '../model/ThemeDocument';
import { ThemeBackdropComponent } from './ThemeBackdropComponent';
import { ThemeSceneArtwork, ThemeAvatarArtwork } from './ThemeSceneArtwork';
import { ReaderBackground } from './ReaderBackground';
import { ReaderPalette, ReaderPattern, ReaderThemeId, resolvePalette } from '../model/ReaderTheme';
import { TextReadingSettings } from '../model/TextReading';
import { Book } from '../model/Book';
import { BookPresentation } from '../model/BookPresentation';
import { ShelfCollectionGroup } from '../model/ShelfCollection';
import { ShelfCollectionFolder } from './ShelfCollectionFolder';
import { ShelfTimelineGroup } from './ShelfTimelineView';
import { PlayerProgressSlider } from './PlayerProgressSlider';
import { PhysicalBookCover } from './PhysicalBookCover';

@ComponentV2
export struct ThemeEditorPreview {
  @Param bundle: AppThemeBundle = new AppThemeBundle('', '', '', '');
  @Param scene: string = 'home';
  @Param night: boolean = false;
  @Param buttonPreview: string = '';
  @Param shelfLayout: string = 'collection';
  @Local appearance: AppAppearance = AppAppearance.current;

  private backdrop(): ThemePageBackdrop { return this.bundle.visual.pages.get(this.scene) ?? new ThemePageBackdrop(); }

  private sampleFolder(empty: boolean): ShelfCollectionGroup {
    const group = new ShelfCollectionGroup(empty ? BookPresentation.UNGROUPED : '', empty ?
      ShelfCollectionGroup.UNGROUPED_TINT : 0);
    if (empty) return group;
    const manager = this.getUIContext().getHostContext()?.resourceManager;
    const title: string = manager?.getStringByNameSync('theme_editor_preview_book') ?? '';
    const author: string = manager?.getStringByNameSync('theme_editor_preview_author') ?? '';
    group.books = ['first', 'second', 'third'].map((id: string): Book => {
      return { id: 'import_theme_preview_' + id, title: title, author: author, narrator: '', cover: '',
        category: '', intro: '', totalDuration: 0, chapterCount: 0, rating: 0, tags: [], chapters: [],
        bookUrl: '', sourceUrl: '' };
    });
    return group;
  }

  @Computed
  get readerPalette(): ReaderPalette {
    return resolvePalette(this.night ? ReaderThemeId.Night : ReaderThemeId.Parchment,
      TextReadingSettings.CUSTOM_BACKGROUND_DEFAULT);
  }

  private previewRole(normal: ThemeButtonRole, variants: ThemeButtonRole[]): ThemeButtonRole {
    return variants.find((role: ThemeButtonRole): boolean => role === this.buttonPreview) ?? normal;
  }

  private menuPreviewRole(): ThemeButtonRole {
    const role = THEME_BUTTON_ROLES.find((item: ThemeButtonRole): boolean => item === this.buttonPreview);
    return role && role.startsWith('button.shelf.') && !this.headerButtons().includes(role) ?
      role : ThemeButtonRole.None;
  }

  private headerButtons(): ThemeButtonRole[] {
    if (this.scene === 'profile') return [ThemeButtonRole.ProfileSettings];
    if (this.scene === 'shelf') {
      const collection: ThemeButtonRole[] = [ThemeButtonRole.ShelfAdd, ThemeButtonRole.ShelfExpand,
        ThemeButtonRole.ShelfCollapse, ThemeButtonRole.ShelfClose];
      if (collection.some((role: ThemeButtonRole): boolean => role === this.buttonPreview)) {
        return [ThemeButtonRole.ShelfAdd,
          this.previewRole(ThemeButtonRole.ShelfExpand, [ThemeButtonRole.ShelfCollapse]), ThemeButtonRole.ShelfClose];
      }
      return [this.previewRole(ThemeButtonRole.ShelfSearch, [ThemeButtonRole.ShelfSearchActive]),
        ThemeButtonRole.ShelfTools];
    }
    const record: ThemeButtonRole[] = [this.previewRole(ThemeButtonRole.RecordFilter, [ThemeButtonRole.RecordFilterActive]),
      ThemeButtonRole.RecordExcerpt,
      this.previewRole(ThemeButtonRole.RecordEdit, [ThemeButtonRole.RecordDone, ThemeButtonRole.RecordLocked])];
    if (this.backdrop().heroHeight > 0 || this.buttonPreview === ThemeButtonRole.RecordChart ||
      this.buttonPreview === ThemeButtonRole.RecordChartActive) {
      record.unshift(this.previewRole(ThemeButtonRole.RecordChart, [ThemeButtonRole.RecordChartActive]));
    }
    if (this.buttonPreview === ThemeButtonRole.RecordBack) record.unshift(ThemeButtonRole.RecordBack);
    if (this.buttonPreview === ThemeButtonRole.RecordHistory) record.push(ThemeButtonRole.RecordHistory);
    return record;
  }

  private headerSymbol(role: ThemeButtonRole): Resource {
    switch (role) {
      case ThemeButtonRole.ShelfTools: return $r('sys.symbol.line_3_horizontal');
      case ThemeButtonRole.ShelfSearch:
      case ThemeButtonRole.ShelfSearchActive: return $r('sys.symbol.magnifyingglass');
      case ThemeButtonRole.ShelfOverviewExpand: return $r('sys.symbol.chevron_down');
      case ThemeButtonRole.ShelfOverviewCollapse: return $r('sys.symbol.chevron_up');
      case ThemeButtonRole.ShelfFilter:
      case ThemeButtonRole.RecordFilter:
      case ThemeButtonRole.RecordFilterActive: return $r('sys.symbol.funnel');
      case ThemeButtonRole.ShelfGroup:
      case ThemeButtonRole.ShelfGroupActive:
      case ThemeButtonRole.ShelfGroupManage: return $r('sys.symbol.folder');
      case ThemeButtonRole.ShelfImport: return $r('sys.symbol.doc_text_badge_arrow_up');
      case ThemeButtonRole.ShelfUpdates: return $r('sys.symbol.arrow_clockwise');
      case ThemeButtonRole.ShelfViewList: return $r('sys.symbol.list_bullet');
      case ThemeButtonRole.ShelfViewTimeline: return $r('sys.symbol.list_bullet');
      case ThemeButtonRole.ShelfViewCollection: return $r('sys.symbol.bookshelf');
      case ThemeButtonRole.ShelfViewGrid: return $r('sys.symbol.square_grid_2x2');
      case ThemeButtonRole.ShelfAdd: return $r('sys.symbol.plus');
      case ThemeButtonRole.ShelfExpand: return $r('sys.symbol.arrow_up_left_and_arrow_down_right');
      case ThemeButtonRole.ShelfCollapse: return $r('sys.symbol.arrow_down_right_and_arrow_up_left');
      case ThemeButtonRole.ShelfClose: return $r('sys.symbol.xmark');
      case ThemeButtonRole.RecordBack: return $r('sys.symbol.chevron_left');
      case ThemeButtonRole.RecordExcerpt: return $r('sys.symbol.bookmark');
      case ThemeButtonRole.ProfileSettings: return $r('sys.symbol.gearshape');
      case ThemeButtonRole.RecordHistory: return $r('sys.symbol.clock');
      case ThemeButtonRole.RecordChart: return $r('sys.symbol.histogram');
      case ThemeButtonRole.RecordChartActive: return $r('sys.symbol.histogram_fill');
      case ThemeButtonRole.RecordDone: return $r('sys.symbol.checkmark');
      case ThemeButtonRole.RecordLocked: return $r('sys.symbol.lock');
      default: return $r('sys.symbol.square_and_pencil');
    }
  }

  @Builder
  private headerButton(role: ThemeButtonRole) {
    if (this.bundle.visual.buttons.get(role)) {
      Image(this.bundle.visual.buttons.get(role) ?? '').width(30).height(30).objectFit(ImageFit.Contain)
    } else {
      Stack() {
        if ((role === ThemeButtonRole.RecordFilter || role === ThemeButtonRole.RecordFilterActive) &&
          this.bundle.visual.icons.get(ThemeIconRole.Filter)) {
          Image(this.bundle.visual.icons.get(ThemeIconRole.Filter) ?? '').width(18).height(18).objectFit(ImageFit.Contain)
        } else {
          SymbolGlyph(this.headerSymbol(role)).fontSize(18)
            .fontColor([role === ThemeButtonRole.ShelfSearchActive || role === ThemeButtonRole.ShelfGroupActive ||
              role === ThemeButtonRole.RecordFilterActive || role === ThemeButtonRole.RecordDone || role === ThemeButtonRole.RecordLocked ?
              this.bundle.visual.colors.brand : this.bundle.visual.colors.iconPrimary])
        }
      }.width(30).height(30).borderRadius(15).backgroundColor(this.bundle.visual.colors.controlFallback)
    }
  }

  @LocalBuilder
  private previewBookCover() {
    Stack({ alignContent: Alignment.BottomStart }) {
      Image(this.bundle.visual.cover.placeholder).width('100%').height('100%').objectFit(ImageFit.Cover)
      if (this.bundle.visual.cover.illustratedPlaceholder) {
        Text($r('app.string.theme_editor_preview_book')).fontSize(18).fontWeight(FontWeight.Bold)
          .fontColor(this.bundle.visual.cover.title).padding(12)
      }
    }.width('100%').height('100%')
  }

  @Builder
  private cover() {
    if (this.scene === 'player') {
      Stack({ alignContent: Alignment.BottomStart }) {
        Image(this.bundle.visual.cover.playerPlaceholder)
          .width('100%').height('100%').objectFit(ImageFit.Cover)
        if (this.bundle.visual.cover.illustratedPlaceholder) {
          Text($r('app.string.theme_editor_preview_book')).fontSize(18).fontWeight(FontWeight.Bold)
            .fontColor(this.bundle.visual.cover.title).padding(12)
        }
      }.width(148).height(148)
        .borderRadius(8).clip(true).border({ width: this.bundle.visual.cover.decoration === 0 ? 0 : 2,
          color: this.bundle.visual.cover.edge })
    } else {
      PhysicalBookCover({ imgWidth: 90, coverContent: this.previewBookCover })
    }
  }

  @Builder
  private tab(role: ThemeIconRole, symbol: Resource, title: Resource, selected: boolean) {
    Column({ space: 4 }) {
      if (this.bundle.visual.icons.get(role) || this.bundle.visual.selectedIcons.get(role)) {
        Image((selected ? this.bundle.visual.selectedIcons.get(role) : undefined) ?? this.bundle.visual.icons.get(role) ?? '')
          .width(25).height(25).objectFit(ImageFit.Contain)
      } else {
        SymbolGlyph(symbol).fontSize(24).fontColor([selected ?
          this.bundle.visual.tabSelectedColor ?? this.bundle.visual.colors.brand :
          this.bundle.visual.tabNormalColor ?? this.bundle.visual.colors.textSecondary])
      }
      Text(title).fontSize(10).fontColor(selected ? this.bundle.visual.tabSelectedColor ?? this.bundle.visual.colors.brand :
        this.bundle.visual.tabNormalColor ?? this.bundle.visual.colors.textSecondary)
    }.layoutWeight(1)
  }

  @Builder
  private readerContent() {
    Column({ space: 12 }) {
      Text($r('app.string.theme_editor_preview_book')).fontSize(12).fontColor(this.readerPalette.secondary)
      Text($r('app.string.theme_editor_preview_reader_chapter')).fontSize(20).fontWeight(FontWeight.Medium)
        .fontColor(this.readerPalette.primary)
      Text($r('app.string.theme_editor_preview_reader_body')).fontSize(16).lineHeight(28).maxLines(8)
        .textOverflow({ overflow: TextOverflow.Ellipsis }).fontColor(this.readerPalette.primary).width('100%')
      Blank()
      Text($r('app.string.theme_editor_preview_reader_progress')).fontSize(12).fontColor(this.readerPalette.secondary)
        .alignSelf(ItemAlign.End)
    }.width('100%').height('100%').padding(24).alignItems(HorizontalAlign.Start)
  }

  build() {
    Stack() {
      if (this.scene === 'reader') {
        ReaderBackground({ palette: this.readerPalette, pattern: ReaderPattern.Image,
          bgImagePath: this.bundle.visual.background.readerImage, overlayAlpha: TextReadingSettings.OVERLAY_DEFAULT })
      } else if (this.backdrop().mode === 'image' || this.backdrop().mode === 'solid' || this.backdrop().mode === 'layered') {
        ThemeBackdropComponent({ backdrop: this.backdrop(), night: this.night || this.scene === 'player',
          contentTopLift: this.scene === 'home' ? AppTheme.HomeContentTopLift : 0 })
      } else if (this.scene === 'player') {
        Image(this.bundle.visual.cover.playerPlaceholder).width('100%').height('100%').objectFit(ImageFit.Cover)
          .blur(this.backdrop().blur)
        Column().width('100%').height('100%').backgroundColor('#0D0D0D').opacity(this.backdrop().veil / 100)
      } else {
        Column().width('100%').height('100%').linearGradient({ angle: 180, colors: [
          [this.bundle.visual.colors.homeTop, 0],
          [this.bundle.visual.colors.homeMid, 0.35],
          [this.bundle.visual.colors.homeBottom, 1]
        ] })
      }
      if (this.scene === 'reader') {
        this.readerContent()
      } else {
        Column({ space: this.scene === 'player' ? 10 : 16 }) {
          Row() {
            Text($r('app.string.theme_editor_preview')).fontSize(12)
              .fontColor(this.scene === 'player' ? '#FFFFFF' : this.bundle.visual.colors.textSecondary)
            Blank()
            if (this.scene === 'shelf' || this.scene === 'record' || this.scene === 'profile') {
              Row({ space: 4 }) {
                ForEach(this.headerButtons(), (role: ThemeButtonRole) => {
                  this.headerButton(role)
                }, (role: ThemeButtonRole): string => role)
              }
            } else if (this.bundle.visual.icons.get(ThemeIconRole.Search)) {
              Image(this.bundle.visual.icons.get(ThemeIconRole.Search) ?? '').width(20).height(20)
            } else {
              SymbolGlyph($r('sys.symbol.magnifyingglass')).fontSize(20).fontColor([this.bundle.visual.colors.iconPrimary])
            }
          }.width('100%')
          if (this.scene === 'shelf' && this.menuPreviewRole() !== ThemeButtonRole.None) {
            Row() {
              Blank()
              this.headerButton(this.menuPreviewRole())
            }.width('100%')
          }
          if (this.backdrop().mode === 'layered' && this.scene !== 'profile') {
            ThemeSceneArtwork({ backdrop: this.backdrop(), artHeight: this.backdrop().layerHeight(280, 440) })
          } else if (this.backdrop().heroHeight > 0) {
            Column().height(Math.max(0, 440 * this.backdrop().heroHeight / 100 -
              (this.scene === 'home' ? 88 - AppTheme.HomeContentTopLift : 88)))
          }
          Text(this.bundle.name).fontSize(24).fontWeight(FontWeight.Bold).maxLines(1)
            .fontColor(this.scene === 'player' ? '#FFFFFF' : this.bundle.visual.colors.textPrimary).width('100%')
          Text($r('app.string.theme_editor_preview_hint')).fontSize(12).width('100%')
            .fontColor(this.scene === 'player' ? '#DDFFFFFF' : this.bundle.visual.colors.textSecondary)
          if (this.scene === 'record' && this.backdrop().mode === 'layered') {
            Text($r('app.string.record_history_heading')).fontSize(16).fontColor(this.bundle.visual.colors.textPrimary)
          } else if (this.scene === 'record') {
            Column({ space: 12 }) {
              Text($r('app.string.theme_editor_preview_record')).fontSize(14).fontColor(this.bundle.visual.colors.textSecondary)
              Text($r('app.string.theme_editor_preview_record_value')).fontSize(32).fontColor(this.bundle.visual.colors.brand)
            }.width('100%').padding(24).backgroundColor(this.bundle.visual.colors.surface).borderRadius(16)
          } else if (this.scene === 'shelf') {
            WithTheme({ colorMode: this.night ? ThemeColorMode.DARK : ThemeColorMode.LIGHT }) {
              if (this.shelfLayout === 'timeline' || this.buttonPreview === ThemeButtonRole.ShelfViewTimeline) {
                Column({ space: 8 }) {
                  Text($r('app.string.shelf_timeline_summary', 1, 3)).fontSize(12).width('100%')
                    .fontColor(this.bundle.visual.timeline.summaryColor ?? this.bundle.visual.colors.textTertiary)
                  ShelfTimelineGroup({ group: this.sampleFolder(false), previewVisual: this.bundle.visual })
                }.width('100%').layoutWeight(1)
              } else {
                Row({ space: 16 }) {
                  ShelfCollectionFolder({ group: this.sampleFolder(false), previewVisual: this.bundle.visual }).layoutWeight(1)
                  ShelfCollectionFolder({ group: this.sampleFolder(true), previewVisual: this.bundle.visual }).layoutWeight(1)
                }.width('100%').alignItems(VerticalAlign.Top)
              }
            }
          } else if (this.scene === 'profile') {
            Stack() {
              if (this.bundle.visual.background.profileCardImage) {
                Image(this.bundle.visual.background.profileCardImage ?? '').width('100%').height(148).objectFit(ImageFit.Cover)
              }
              Column({ space: 16 }) {
                if (this.backdrop().mode === 'layered') {
                  Row({ space: 10 }) {
                    ThemeAvatarArtwork({ backdrop: this.backdrop() }) {
                      SymbolGlyph($r('sys.symbol.person_fill')).fontSize(40).fontColor([this.bundle.visual.colors.brand])
                    }
                    if (this.backdrop().layerAccount) {
                      Image(this.backdrop().layerAccount).width(80).height(64).objectFit(ImageFit.Contain)
                    }
                  }
                } else {
                  SymbolGlyph($r('sys.symbol.person_fill')).fontSize(40).fontColor([this.bundle.visual.colors.brand])
                }
                Text($r('app.string.theme_editor_preview_author')).fontSize(18).fontColor(this.bundle.visual.colors.textPrimary)
              }.width('100%').height(148)
            }.width('100%').borderRadius(16).clip(true).backgroundColor(this.bundle.visual.colors.surface)
          } else if (this.scene === 'player') {
            this.cover()
            PlayerProgressSlider({ value: 36, barHeight: 24, interactive: true,
              progressStyle: this.bundle.visual.playerProgress })
              .hitTestBehavior(HitTestMode.None)
            Text($r('app.string.theme_editor_preview_progress')).fontSize(12).fontColor('#DDFFFFFF')
            Row({ space: 32 }) {
              SymbolGlyph($r('sys.symbol.backward_end_fill')).fontSize(22).fontColor(['#FFFFFF'])
              SymbolGlyph($r('sys.symbol.play_fill')).fontSize(36).fontColor(['#FFFFFF'])
              SymbolGlyph($r('sys.symbol.forward_end_fill')).fontSize(22).fontColor(['#FFFFFF'])
            }.height(48)
          } else {
            Row({ space: 16 }) {
              this.cover()
              Column({ space: 12 }) {
                Text($r('app.string.theme_editor_preview_book')).fontSize(18).fontWeight(FontWeight.Medium)
                  .fontColor(this.bundle.visual.colors.textPrimary)
                Text($r('app.string.theme_editor_preview_author')).fontSize(12).fontColor(this.bundle.visual.colors.textSecondary)
                Row().width(70).height(5).borderRadius(3).backgroundColor(this.bundle.visual.colors.brand)
              }.alignItems(HorizontalAlign.Start).layoutWeight(1)
            }.width('100%').padding(12).borderRadius(16).backgroundColor(this.bundle.visual.colors.surface)
          }
          Blank()
          if (this.scene !== 'player') {
            if (this.appearance.verticalBottomTabs) {
              Row({ space: 10 }) {
                SymbolGlyph($r('sys.symbol.play_fill')).fontSize(16).fontColor([this.bundle.visual.colors.brand])
                Text($r('app.string.theme_editor_preview_book')).fontSize(12).fontColor(this.bundle.visual.colors.textPrimary)
                Blank()
              }.width('100%').padding(10).backgroundColor(this.bundle.visual.colors.controlFallback).borderRadius(20)
            }
            Row() {
              this.tab(ThemeIconRole.Home, $r('sys.symbol.house_fill'), $r('app.string.theme_editor_home'), this.scene === 'home')
              this.tab(ThemeIconRole.Shelf, $r('sys.symbol.bookshelf'), $r('app.string.theme_editor_shelf'), this.scene === 'shelf')
              this.tab(ThemeIconRole.Record, $r('sys.symbol.calendar_fill'), $r('app.string.theme_editor_record'), this.scene === 'record')
              this.tab(ThemeIconRole.Profile, $r('sys.symbol.person_fill'), $r('app.string.theme_editor_profile'), this.scene === 'profile')
            }.width('100%').padding({ top: 12, bottom: 12 }).borderRadius(28)
              .backgroundColor(this.bundle.visual.colors.controlFallback)
          }
        }.width('100%').height('100%').padding(20)
      }
    }.width('100%').height(440).borderRadius(24).clip(true)
      .backgroundColor(this.bundle.visual.colors.background)
  }
}
