/*
 * 网页阅读模式正文抽取：在隐身 ArkWeb 页面内运行。
 * 目标：定位正文容器，清理导航与广告区域，按 DOM 顺序输出文字块与配图地址。
 * 输出：JSON 字符串 { ok, title, byline, site, url, blocks }。
 */
(function () {
  'use strict';
  var MAX_BLOCKS_CHARS = 360000;
  var MAX_BLOCK_TEXT = 20000;
  var MAX_IMAGES = 40;
  var MAX_JSON_LENGTH = 1900000;
  var MAX_CANDIDATES = 4000;
  var REMOVE_TAGS = 'script,style,noscript,template,nav,aside,footer,header,form,button,input,select,textarea,iframe,video,audio,canvas,object,embed,svg,dialog,link,meta';
  var NEGATIVE = /(^|[-_ ])(ad|ads|adv|advert|advertisement|banner|sponsor|promo|share|social|comment|comments|disqus|related|recommend|footer|header|nav|menu|sidebar|breadcrumb|pagination|pager|popup|modal|cookie|subscribe|newsletter|login|signin|toolbar|widget|download|qrcode|copyright)([-_ ]|$)/i;
  var POSITIVE = /(^|[-_ ])(article|content|entry|post|story|main|body|text|detail|read|rich_media)([-_ ]|$)/i;
  var BLOCK_TAGS = { p: 1, div: 1, section: 1, article: 1, main: 1, ul: 1, ol: 1, li: 1,
    blockquote: 1, pre: 1, table: 1, figure: 1, h1: 1, h2: 1, h3: 1, h4: 1, h5: 1, h6: 1 };

  function cleanText(value) {
    var text = String(value || '');
    text = text.replace(/\u00a0/g, ' ').replace(/[\t\r\f\v]+/g, ' ');
    text = text.replace(/[ ]{2,}/g, ' ');
    text = text.replace(/\n[ ]+/g, '\n').replace(/[ ]+\n/g, '\n');
    text = text.replace(/\n{3,}/g, '\n\n');
    return text.trim();
  }

  function elementText(element) {
    if (!element) return '';
    return cleanText(element.innerText || element.textContent || '');
  }

  function metaContent(name) {
    var node = document.querySelector('meta[property="' + name + '"],meta[name="' + name + '"]');
    return node ? cleanText(node.getAttribute('content')) : '';
  }

  function identifier(element) {
    return String(element.id || '') + ' ' + String(element.className || '');
  }

  function linkLength(element) {
    var links = element.querySelectorAll('a');
    var total = 0;
    for (var index = 0; index < links.length; index++) total += elementText(links[index]).length;
    return total;
  }

  function scoreContainer(element, text) {
    var score = 0;
    var tag = element.tagName;
    if (tag === 'ARTICLE') score += 60;
    else if (tag === 'MAIN') score += 30;
    else if (tag === 'SECTION') score += 10;
    score += Math.min(120, text / 80);
    score += Math.min(40, element.querySelectorAll('p').length * 4);
    var name = identifier(element);
    if (POSITIVE.test(name)) score += 25;
    if (NEGATIVE.test(name)) score -= 60;
    if (text > 0 && linkLength(element) / text > 0.35) score -= 80;
    return score;
  }

  function pickContainer() {
    var best = null;
    var bestScore = 0;
    var nodes = document.querySelectorAll('article,main,section,div,td');
    var limit = Math.min(nodes.length, MAX_CANDIDATES);
    for (var index = 0; index < limit; index++) {
      var element = nodes[index];
      var text = elementText(element);
      if (text.length < 160) continue;
      var score = scoreContainer(element, text.length);
      if (score > bestScore) { bestScore = score; best = element; }
    }
    if (best !== null && bestScore > 30) return best;
    var article = document.querySelector('article');
    if (article && elementText(article).length > 160) return article;
    return document.body;
  }

  function shouldRemove(element) {
    if (element.hasAttribute('hidden')) return true;
    if (element.getAttribute('aria-hidden') === 'true') return true;
    var role = String(element.getAttribute('role') || '').toLowerCase();
    if (role === 'navigation' || role === 'complementary' || role === 'banner' || role === 'contentinfo') return true;
    if (NEGATIVE.test(identifier(element))) return true;
    var style = String(element.getAttribute('style') || '').toLowerCase();
    if (style.indexOf('display:none') >= 0 || style.indexOf('visibility:hidden') >= 0) return true;
    return false;
  }

  function prune(root) {
    var removable = root.querySelectorAll(REMOVE_TAGS);
    for (var index = 0; index < removable.length; index++) {
      var node = removable[index];
      if (node && node.parentNode) node.parentNode.removeChild(node);
    }
    var all = root.querySelectorAll('div,section,aside,ul,ol,span,p');
    for (var item = 0; item < all.length; item++) {
      var candidate = all[item];
      if (candidate && candidate.parentNode && shouldRemove(candidate)) candidate.parentNode.removeChild(candidate);
    }
  }

  function absoluteUrl(raw) {
    var value = String(raw || '').trim();
    if (!value) return '';
    if (/^data:/i.test(value) || /^blob:/i.test(value) || /^javascript:/i.test(value)) return '';
    try {
      var resolved = new URL(value, document.baseURI).href;
      return /^https?:\/\//i.test(resolved) ? resolved : '';
    } catch (_error) {
      return '';
    }
  }

  function srcsetUrl(value) {
    var best = '';
    var bestWeight = -1;
    var parts = String(value || '').split(',');
    for (var index = 0; index < parts.length; index++) {
      var piece = parts[index].trim();
      if (!piece) continue;
      var fields = piece.split(/\s+/);
      var url = fields[0];
      var weight = 1;
      if (fields.length > 1) {
        var descriptor = fields[1];
        if (/w$/i.test(descriptor)) weight = parseInt(descriptor, 10) || 0;
        else if (/x$/i.test(descriptor)) weight = (parseFloat(descriptor) || 1) * 800;
      }
      if (weight > bestWeight) { bestWeight = weight; best = url; }
    }
    return best;
  }

  function imageUrl(image) {
    var width = parseInt(image.getAttribute('width') || '0', 10);
    var height = parseInt(image.getAttribute('height') || '0', 10);
    if (width > 0 && width < 80) return '';
    if (height > 0 && height < 60) return '';
    var source = srcsetUrl(image.getAttribute('srcset'));
    if (!source) source = srcsetUrl(image.getAttribute('data-srcset'));
    var attributes = ['data-src', 'data-original', 'data-lazy-src', 'data-actualsrc', 'data-url', 'src'];
    for (var index = 0; index < attributes.length; index++) {
      if (source) break;
      source = image.getAttribute(attributes[index]) || '';
    }
    if (!source) source = image.currentSrc || '';
    var resolved = absoluteUrl(source);
    if (/\.svg(\?|#|$)/i.test(resolved)) return '';
    return resolved;
  }

  function addImage(image, blocks, seen) {
    var url = imageUrl(image);
    if (!url || seen[url]) return;
    seen[url] = true;
    var block = { kind: 'image', text: '', image: url, alt: cleanText(image.getAttribute('alt') || image.getAttribute('title') || '') };
    blocks.push(block);
  }

  function addText(kind, text, blocks) {
    var value = cleanText(text);
    if (value.length < 2) return;
    blocks.push({ kind: kind, text: value, image: '', alt: '' });
  }

  function hasBlockChildren(element) {
    var children = element.children;
    for (var index = 0; index < children.length; index++) {
      var tag = children[index].tagName.toLowerCase();
      if (BLOCK_TAGS[tag]) return true;
    }
    return false;
  }

  function emitParagraph(element, blocks, seen) {
    var images = element.querySelectorAll('img');
    for (var index = 0; index < images.length; index++) addImage(images[index], blocks, seen);
    var text = elementText(element);
    var linked = linkLength(element);
    if (text.length < 120 && linked > text.length * 0.6) return;
    addText('paragraph', text, blocks);
  }

  function walk(node, blocks, seen) {
    var children = node.children;
    for (var index = 0; index < children.length; index++) {
      var child = children[index];
      var tag = child.tagName.toLowerCase();
      if (tag === 'img') { addImage(child, blocks, seen); continue; }
      if (tag === 'figure') {
        var figureImages = child.querySelectorAll('img');
        for (var figureIndex = 0; figureIndex < figureImages.length; figureIndex++) addImage(figureImages[figureIndex], blocks, seen);
        var caption = child.querySelector('figcaption');
        if (caption) addText('caption', elementText(caption), blocks);
        continue;
      }
      if (/^h[1-6]$/.test(tag)) { addText('heading', elementText(child), blocks); continue; }
      if (tag === 'blockquote') { addText('quote', elementText(child), blocks); continue; }
      if (tag === 'pre') { addText('paragraph', elementText(child), blocks); continue; }
      if (tag === 'p') { emitParagraph(child, blocks, seen); continue; }
      if (tag === 'li') {
        var itemImages = child.querySelectorAll('img');
        for (var itemIndex = 0; itemIndex < itemImages.length; itemIndex++) addImage(itemImages[itemIndex], blocks, seen);
        addText('item', elementText(child), blocks);
        continue;
      }
      if (tag === 'ul' || tag === 'ol' || tag === 'table' || tag === 'tbody' || tag === 'tr' || tag === 'td') {
        walk(child, blocks, seen);
        continue;
      }
      if (hasBlockChildren(child)) { walk(child, blocks, seen); continue; }
      emitParagraph(child, blocks, seen);
    }
  }

  function fallbackBlocks() {
    var blocks = [];
    var seen = {};
    var paragraphs = document.body ? document.body.querySelectorAll('p,li,h1,h2,h3,blockquote,img') : [];
    for (var index = 0; index < paragraphs.length; index++) {
      var element = paragraphs[index];
      var tag = element.tagName.toLowerCase();
      if (tag === 'img') addImage(element, blocks, seen);
      else if (tag === 'li') addText('item', elementText(element), blocks);
      else if (tag === 'blockquote') addText('quote', elementText(element), blocks);
      else if (/^h[1-6]$/.test(tag)) addText('heading', elementText(element), blocks);
      else addText('paragraph', elementText(element), blocks);
    }
    return blocks;
  }

  function limitBlocks(blocks) {
    var result = [];
    var imageCount = 0;
    var chars = 0;
    var previous = '';
    for (var index = 0; index < blocks.length; index++) {
      var block = blocks[index];
      if (block.kind === 'image') {
        if (imageCount >= MAX_IMAGES) continue;
        imageCount++;
        result.push(block);
        continue;
      }
      var text = String(block.text || '').slice(0, MAX_BLOCK_TEXT);
      if (text.length < 2 || text === previous) continue;
      previous = text;
      chars += text.length;
      if (chars > MAX_BLOCKS_CHARS) break;
      result.push({ kind: block.kind, text: text, image: '', alt: '' });
    }
    return result;
  }

  try {
    var root = pickContainer();
    var title = metaContent('og:title') || metaContent('twitter:title');
    if (!title && root) {
      var heading = root.querySelector('h1') || document.querySelector('article h1') || document.querySelector('h1');
      if (heading) title = elementText(heading);
    }
    if (!title) title = cleanText(document.title);
    var byline = metaContent('article:author') || metaContent('author');
    if (!byline) {
      var authorNode = document.querySelector('[rel="author"],.author,.byline,.article-author');
      if (authorNode) byline = elementText(authorNode);
    }
    var site = metaContent('og:site_name') || location.hostname;
    var blocks = [];
    if (root) {
      var clone = root.cloneNode(true);
      prune(clone);
      walk(clone, blocks, {});
    }
    if (blocks.length === 0) blocks = fallbackBlocks();
    blocks = limitBlocks(blocks);
    var payload = { ok: blocks.length > 0, error: blocks.length > 0 ? '' : 'empty',
      title: title, byline: byline, site: site, url: location.href, blocks: blocks };
    var output = JSON.stringify(payload);
    while (output.length > MAX_JSON_LENGTH && blocks.length > 1) {
      blocks.pop();
      payload.blocks = blocks;
      output = JSON.stringify(payload);
    }
    return output;
  } catch (error) {
    return JSON.stringify({ ok: false, error: String(error && error.message ? error.message : error),
      title: '', byline: '', site: '', url: location.href, blocks: [] });
  }
})();
