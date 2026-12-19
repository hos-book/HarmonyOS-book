import { OneShotTransitionCoordinator } from './OneShotTransition';

/** 主标签选书时，双栏右侧的书籍详情共用一个路由位置。 */
export function openMainBookDetail(stack: NavPathStack, parallel: boolean, bookId: string,
  onPop?: () => void): void {
  const top: number = stack.size() - 1;
  if (parallel && stack.getAllPathName()[top] === 'detail') {
    OneShotTransitionCoordinator.getInstance().discardPending();
    if (stack.getParamByIndex(top) === bookId) return;
    stack.replacePath({ name: 'detail', param: bookId, onPop: onPop }, false);
    return;
  }
  stack.pushPath({ name: 'detail', param: bookId, onPop: onPop });
}
