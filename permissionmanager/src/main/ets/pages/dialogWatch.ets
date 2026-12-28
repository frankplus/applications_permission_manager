/*
 * Copyright (c) 2026 Eclipse Oniro for OpenHarmony contributors.
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
 */

import display from '@ohos.display';
import window from '@ohos.window';
import common from '@ohos.app.ability.common';
import { Log } from '../common/utils/utils';
import { EventObserver } from '../common/observer/EventObserver';
import { ButtonStatus } from '../common/model/definition';
import { CallerAppInfo, PermissionGroupConfig } from '../common/model/typedef';
import { buttonResource } from '../common/model/permissionGroup';
import { GrantDialogIntent } from '../ServiceExtAbility/GrantDialogIntent';
import { GrantDialogViewModel } from '../ServiceExtAbility/GrantDialogViewModel';
import { GrantDialogViewState } from '../ServiceExtAbility/GrantDialogViewState';

const EVENT_BUNDLE_RESOURCES_CHANGED = 'usual.event.BUNDLE_RESOURCES_CHANGED';
const ALLOW_COLOR = '#0A59F7';
const DENY_COLOR = '#33FFFFFF';
const SIDE = 12;
const ROUND = 44;

/** The permission dialog of a watch: the whole screen, one question at a time. */
@Entry({ useSharedStorage: true })
@Component
struct dialogWatchPage {
  private context = this.getUIContext().getHostContext() as common.ServiceExtensionContext;
  private resourceChangeObserver: EventObserver = new EventObserver([EVENT_BUNDLE_RESOURCES_CHANGED]);
  @LocalStorageLink('callerAppInfo') callerAppInfo: CallerAppInfo = {} as CallerAppInfo;
  @LocalStorageLink('win') win: window.Window = {} as window.Window;
  @State viewModel: GrantDialogViewModel = new GrantDialogViewModel(this.callerAppInfo, this.win);
  @State viewState: GrantDialogViewState = this.viewModel.getViewState();
  @State ready: boolean = false;
  /** The answer is written before the next question shows, so a second tap must not answer that one. */
  @State busy: boolean = false;
  private scroller: Scroller = new Scroller();
  /** The system never makes a dialog window as small as a watch, so the page keeps to the screen itself. */
  private screen: display.Display = display.getDefaultDisplaySync();

  private refreshData = (): void => {
    try {
      this.viewModel.processIntent(new GrantDialogIntent.RefreshIntent(this.context, this.callerAppInfo));
    } catch (error) {
      Log.error(`refresh failed, code: ${error.code}, message: ${error.message}.`);
    }
  }

  aboutToAppear(): void {
    this.viewModel.processIntent(new GrantDialogIntent.InitIntent(this.context)).then(() => {
      this.ready = this.viewState.grantGroups.length > 0;
    })
    this.context.eventHub.on('refresh', this.refreshData);
    this.resourceChangeObserver.register(this.refreshData);
  }

  aboutToDisappear(): void {
    this.context.eventHub.off('refresh', this.refreshData);
    this.resourceChangeObserver.unregister();
  }

  /** Only an answer closes the dialog: the app waits for it. */
  onBackPress(): boolean {
    return true;
  }

  private group(): PermissionGroupConfig {
    return this.viewState.grantGroups[this.viewState.curIndex];
  }

  private async answer(status: ButtonStatus): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    const last: boolean = this.viewState.curIndex === this.viewState.grantGroups.length - 1;
    await this.viewModel.processIntent(
      new GrantDialogIntent.ClickIntent(this.context, this.group(), this.callerAppInfo, status));
    if (!last) {
      this.scroller.scrollEdge(Edge.Top);
      this.busy = false;
    }
  }

  @Builder
  question() {
    Column({ space: 4 }) {
      Image(this.group().icon).width(24).height(24).fillColor(Color.White)
      if (this.viewState.grantGroups.length > 1) {
        Text(`${this.viewState.curIndex + 1} / ${this.viewState.grantGroups.length}`)
          .fontSize(11)
          .fontColor('#99FFFFFF')
      }
      Text(this.group().title)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(Color.White)
        .textAlign(TextAlign.Center)
      if (this.group().reason) {
        Text(this.group().reason)
          .fontSize(12)
          .fontColor('#99FFFFFF')
          .textAlign(TextAlign.Center)
      }
    }
    .width('100%')
  }

  @Builder
  round(status: ButtonStatus, allow: boolean) {
    Column() {
      SymbolGlyph(allow ? $r('sys.symbol.checkmark') : $r('sys.symbol.xmark'))
        .fontSize(24)
        .fontColor([Color.White])
    }
    .width(ROUND)
    .height(ROUND)
    .borderRadius(ROUND / 2)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(allow ? ALLOW_COLOR : DENY_COLOR)
    .accessibilityLevel('yes')
    .accessibilityText(buttonResource.get(status))
    .onClick(() => {
      this.answer(status);
    })
  }

  build() {
    Column() {
      if (this.ready) {
        Scroll(this.scroller) {
          Column({ space: 8 }) {
            this.question()
            // More than yes and no, such as "only this time": the answers need their names.
            if (this.group().buttonList.length !== 2) {
              ForEach(this.group().buttonList, (status: ButtonStatus) => {
                Text(buttonResource.get(status))
                  .fontSize(13)
                  .fontColor(Color.White)
                  .textAlign(TextAlign.Center)
                  .width('100%')
                  .padding({ left: 10, right: 10, top: 10, bottom: 10 })
                  .borderRadius(20)
                  .backgroundColor(status === ButtonStatus.DENY || status === ButtonStatus.CANCEL ? DENY_COLOR :
                    ALLOW_COLOR)
                  .onClick(() => {
                    this.answer(status);
                  })
              }, (status: ButtonStatus) => status.toString())
            }
          }
          .padding({ left: SIDE, right: SIDE, top: 10, bottom: 10 })
        }
        .width('100%')
        .layoutWeight(1)
        .align(Alignment.Top)
        .edgeEffect(EdgeEffect.Spring)

        if (this.group().buttonList.length === 2) {
          // Close together, so that a round screen does not cut them.
          Row({ space: 20 }) {
            this.round(this.group().buttonList[0], false)
            this.round(this.group().buttonList[1], true)
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)
          .padding({ top: 6, bottom: 14 })
        }
      }
    }
    .width(this.getUIContext().px2vp(this.screen.width))
    .height(this.getUIContext().px2vp(this.screen.height))
    .backgroundColor(Color.Black)
  }
}
