import Foundation

/// Finds a page's comment section, by the names comment services and sites give theirs, and reads the
/// comments out of it: who, when, what, and how deep in a chain of replies.
enum CommentFinder {
    /// The message comment frames send what they read with.
    static let message = "nobuComments"

    static let script = #"""
    (function () {
      if (window.nobuComments) { return; }

      var inFrame = window.self !== window.top;
      if (inFrame && !/disqus|giscus|utteranc|cusdis|hyvor|commento|fastcomments|remark|comment|about:srcdoc/i.test(location.href)) { return; }

      var known = '#disqus_thread, .giscus, .utterances, #remark42, #cusdis_thread, #hyvor-talk-view, ' +
        'hyvor-talk-comments, .fb-comments, #commento, #isso-thread, #graphcomment, #waline, #vcomments, #twikoo, ' +
        '#HCB_comment_box, #fastcomments-widget';
      var named = '#comments, #comment, #comment-section, #comments-section, .comments-area, .comments, ' +
        '.comment-section, .comments-section, .comment-list, .commentlist, [id*="comment" i], [class*="comment" i], ' +
        '[data-comments], iframe[src*="comment" i], iframe[src*="disqus" i]';
      var heading = /^\s*(\(?[\d.,kK]+\)?\s*)?(comments?|discussions?|komentar|commentaires?|comentarios?|comentários|kommentare|commenti|yorumlar|коммента\S+|コメント|댓글|评论|評論|bình luận)/i;

      function visible(element) {
        var style = getComputedStyle(element);
        return style.display !== 'none' && style.visibility !== 'hidden';
      }

      // A wrapper of the whole page is never the comment section, whatever its class is called.
      function tooBig(element) {
        if (element === document.body || element === document.documentElement || element.tagName === 'MAIN') { return true; }
        var images = element.querySelectorAll('img').length;
        var avatars = element.querySelectorAll('img[class*="avatar" i], [class*="avatar" i] img').length;
        return images - avatars > 60 && element.querySelectorAll('textarea').length === 0;
      }

      function weight(element) {
        var score = Math.min(element.innerText ? element.innerText.length : 0, 4000) / 10;
        score += Math.min(element.offsetHeight, 2000) / 10;
        score += element.querySelectorAll('textarea, [contenteditable="true"]').length * 150;
        score += Math.min(element.querySelectorAll('[class*="avatar" i], time').length, 30) * 12;
        if (/comments?([-_ ]?(section|area|list|widget|container|wrap))?$/i.test(element.id || '')) { score += 200; }
        if (/^(A|BUTTON|SPAN|SVG)$/i.test(element.tagName)) { score -= 500; }
        return score;
      }

      function find() {
        var direct = document.querySelector(known);
        if (direct && visible(direct)) { return direct; }
        var found = [];
        document.querySelectorAll(named).forEach(function (element) {
          if (visible(element) && !tooBig(element)) { found.push(element); }
        });
        document.querySelectorAll('h1, h2, h3, h4, h5, summary, legend, [role="heading"], [class*="title"], [class*="head"]').forEach(function (element) {
          var text = element.textContent || '';
          if (text.length > 80 || !heading.test(text) || !visible(element)) { return; }
          var section = element.closest('section, article, aside, form') || element.parentElement;
          for (var i = 0; section && i < 3 && section.offsetHeight < 160; i++) { section = section.parentElement; }
          if (section && !tooBig(section)) { found.push(section); }
        });
        document.querySelectorAll('textarea').forEach(function (element) {
          if (!/comment|thought|reply|discuss/i.test(element.placeholder || element.name || '')) { return; }
          var section = element.closest('section, [class*="widget" i]');
          if (section && !tooBig(section)) { found.push(section); }
        });
        var best = null;
        var top = 0;
        found.forEach(function (element) {
          var score = weight(element);
          if (score > top) { top = score; best = element; }
        });
        return best;
      }

      // Opens a section that waits for a tap.
      function open() {
        var pattern = /^(show|load|view|open|see|read)?\s*(all\s*)?(\(?[\d.,kK]+\)?\s*)?comments?(\s*\(?[\d.,kK]*\)?)?$/i;
        document.querySelectorAll('button, [role="button"], summary, a[href^="#"]').forEach(function (element) {
          if (element.dataset.nobuOpened || !visible(element)) { return; }
          var label = (element.getAttribute('aria-label') || element.textContent || '').trim();
          if (pattern.test(label)) { element.dataset.nobuOpened = '1'; element.click(); }
        });
      }

      var hidden = [];
      var target = null;

      function restore() {
        hidden.forEach(function (entry) {
          if (entry[1]) { entry[0].style.setProperty('display', entry[1], entry[2]); } else { entry[0].style.removeProperty('display'); }
        });
        hidden = [];
      }

      function isolate(element) {
        restore();
        for (var node = element; node && node !== document.body; node = node.parentElement) {
          if (!node.parentElement) { break; }
          Array.prototype.forEach.call(node.parentElement.children, function (sibling) {
            if (sibling === node || /^(SCRIPT|STYLE|LINK|META)$/.test(sibling.tagName)) { return; }
            hidden.push([sibling, sibling.style.getPropertyValue('display'), sibling.style.getPropertyPriority('display')]);
            sibling.style.setProperty('display', 'none', 'important');
          });
        }
      }

      // Reading the comments out of the section.

      var unit = '(s|secs?|seconds?|m|mins?|minutes?|h|hrs?|hours?|d|days?|w|wks?|weeks?|mo|mos|mths?|months?|y|yrs?|years?)';
      var ago = new RegExp('^\\W*(edited\\s*)?(just now|yesterday|today|(about |over |almost |~)?(an?|one|a few|\\d+)\\s*' + unit + '\\.?\\s+ago)\\b.{0,24}$', 'i');
      var shortAgo = new RegExp('^\\d+\\s*' + unit + '$', 'i');
      var date = /^\W*(\d{4}[-\/.]\d{1,2}[-\/.]\d{1,2}|\d{1,2}[-\/.]\d{1,2}[-\/.]\d{2,4}|[A-Z][a-z]{2,8}\.? \d{1,2}(st|nd|rd|th)?,? (\d{4}|at)|\d{1,2} [A-Z][a-z]{2,8}\.? \d{4})\b.{0,30}$/;

      function clean(value) { return (value || '').replace(/\s+/g, ' ').trim(); }

      function names(element) {
        return (typeof element.className === 'string' ? element.className : '') + ' ' + (element.id || '') + ' ' + (element.getAttribute('itemprop') || '');
      }

      function isTime(element) {
        var value = clean(element.textContent);
        if (!value || value.length > 60) { return false; }
        if (element.tagName === 'TIME') { return true; }
        if (element.childElementCount > 1 || element.querySelector('time')) { return false; }
        if (ago.test(value) || date.test(value)) { return true; }
        return /time|date|ago/i.test(names(element)) && shortAgo.test(value);
      }

      // Each comment says when it was written: the smallest elements that do.
      function times(root) {
        var all = Array.prototype.filter.call(root.querySelectorAll('time, span, a, small, div, p, em, i, abbr, li'), isTime);
        return all.filter(function (element) {
          return !all.some(function (other) { return other !== element && element.contains(other); });
        });
      }

      function words(root) {
        var out = '';
        (function walk(node) {
          if (node.nodeType === 3) { out += node.nodeValue.replace(/\s+/g, ' '); return; }
          if (node.nodeType !== 1 || /^(SCRIPT|STYLE|BUTTON|SVG|TEXTAREA|NOSCRIPT)$/i.test(node.tagName)) { return; }
          if (node.tagName === 'BR') { out += '\n'; return; }
          if (node.tagName === 'IMG') { if (node.alt && node.alt.length < 12) { out += node.alt; } return; }
          var spoiler = /spoiler/i.test(names(node));
          var block = /^(P|DIV|LI|BLOCKQUOTE|UL|OL|H[1-6])$/.test(node.tagName);
          if (block && out && !/\n$/.test(out)) { out += '\n'; }
          if (spoiler) { out += '~!'; }
          node.childNodes.forEach(walk);
          if (spoiler) { out += '!~'; }
          if (block && !/\n$/.test(out)) { out += '\n'; }
        })(root);
        return out.replace(/[ \t]*\n[ \t]*/g, '\n').replace(/\n{3,}/g, '\n\n').trim();
      }

      function all(root, selector, test) {
        return Array.prototype.filter.call(root.querySelectorAll(selector), test);
      }

      function read(root) {
        var marks = times(root);
        var found = [];
        var seen = [];
        marks.forEach(function (mark) {
          // As far up as nothing else says when it was written: the comment without its replies.
          var block = mark;
          while (block !== root && block.parentElement) {
            var up = block.parentElement;
            if (marks.some(function (other) { return other !== mark && up.contains(other); })) { break; }
            block = up;
          }
          var author = null;
          all(block, '[class*="author" i], [class*="user" i], [class*="name" i], [class*="nick" i], [rel="author"], a[href*="/u/"], a[href*="/user"], a[href*="/profile"], a[href*="/member"], cite, b', function (element) {
            var value = clean(element.textContent);
            return value && value.length <= 40 && !element.contains(mark) && !mark.contains(element) && !ago.test(value) && !/^[\d.,]+$/.test(value) &&
              !element.closest('[class*="avatar" i], [aria-hidden="true"], button');
          }).some(function (element) { author = element; return true; });
          // The name itself: a wrapper may hold a badge or "says:" as well.
          var inner = author && author.querySelector('.fn, [class*="name" i], cite, b, strong, a');
          if (inner && clean(inner.textContent)) { author = inner; }
          while (author && author.childElementCount === 1 && clean(author.firstElementChild.textContent) === clean(author.textContent)) { author = author.firstElementChild; }

          var bodies = all(block, '*', function (element) {
            return /content|body|text|message|markdown|rendered|descr/i.test(names(element)) && !element.contains(mark) &&
              !(author && element.contains(author)) && !/^(BUTTON|TEXTAREA|A|FORM)$/.test(element.tagName) && !element.closest('form, textarea');
          });
          if (!bodies.length) {
            bodies = all(block, 'p, div, span, blockquote, dd', function (element) {
              return !element.contains(mark) && !(author && (element.contains(author) || author.contains(element))) &&
                !element.querySelector('button, textarea') && !element.closest('button, textarea, form, a');
            });
          }
          var body = null;
          var size = 0;
          bodies.forEach(function (element) {
            var length = clean(element.textContent).length + element.querySelectorAll('img').length * 5;
            if (length > size) { size = length; body = element; }
          });
          if (!body) { return; }
          var said = words(body);
          var pictures = all(body, 'img', function (image) {
            return !/avatar|emoji/i.test(names(image)) && (image.naturalWidth === 0 || image.naturalWidth > 47);
          }).map(function (image) { return image.currentSrc || image.src; }).slice(0, 4);
          if (!said && !pictures.length) { return; }
          var face = all(block, 'img', function (image) { return !body.contains(image); })[0] ||
            (block.previousElementSibling && block.previousElementSibling.querySelector('img'));
          var like = all(block, '[class*="like" i], [class*="vote" i], [class*="score" i], [aria-label*="like" i], [aria-label*="upvote" i]', function (element) {
            return !/dislike|downvote/i.test(names(element) + (element.getAttribute('aria-label') || '')) && /\d/.test(element.textContent) &&
              clean(element.textContent).length < 14 && !body.contains(element);
          })[0];
          // Where the text begins: names may follow a picture.
          var place = body;
          while (place !== block && place.parentElement && /inline|contents/.test(getComputedStyle(place).display)) { place = place.parentElement; }
          var who = author ? clean(author.textContent) : '';
          var key = who + '\u0001' + clean(mark.textContent) + '\u0001' + said;
          if (seen.indexOf(key) >= 0) { return; }
          seen.push(key);
          found.push({
            author: who,
            time: clean(mark.textContent),
            text: said,
            avatar: face ? (face.currentSrc || face.src || '') : '',
            likes: like ? (clean(like.textContent).match(/-?[\d.,]+[kKmM]?/) || [''])[0] : '',
            images: pictures,
            left: Math.round(place.getBoundingClientRect().left)
          });
        });
        // Replies are set in from what they answer.
        var lefts = [];
        found.map(function (comment) { return comment.left; }).sort(function (a, b) { return a - b; }).forEach(function (left) {
          if (!lefts.length || left - lefts[lefts.length - 1] > 6) { lefts.push(left); }
        });
        found.forEach(function (comment) {
          comment.depth = 0;
          lefts.forEach(function (left, index) { if (comment.left >= left - 6) { comment.depth = index; } });
          delete comment.left;
        });
        return found;
      }

      function waiting(pattern) {
        var root = target || document.body;
        return all(root, 'button, a, [role="button"], summary, span[tabindex]', function (element) {
          var label = clean(element.getAttribute('aria-label') || element.textContent);
          return label.length < 50 && pattern.test(label) && visible(element) && element.offsetHeight > 0 && !element.disabled;
        });
      }

      var more = /^((load|show|view|see)\s+(more|older|previous|next|all)(\s+\d+)?(\s+(comments?|replies))?|more comments?|older comments?|load comments?)\W*$/i;
      var replies = /^(view|show|load|see)?\s*(all\s*)?(\d+\s*)(more\s*)?repl(y|ies)\b.{0,12}$/i;

      window.nobuComments = {
        // Looks for the comments and scrolls to them: 'found', 'loading' or 'none'.
        look: function () {
          open();
          var next = find();
          if (!next) {
            window.scrollTo(0, document.documentElement.scrollHeight);
            return 'none';
          }
          var moved = next !== target;
          target = next;
          target.scrollIntoView({ block: 'start' });
          var length = (target.innerText || '').length;
          return !moved && (length > 200 || target.querySelector('iframe')) ? 'found' : 'loading';
        },
        only: function (on) {
          if (on && target) {
            isolate(target);
            window.scrollTo(0, 0);
          } else {
            restore();
            if (target) { target.scrollIntoView({ block: 'start' }); }
          }
          return !!target;
        },
        // The comments as JSON.
        read: function () {
          var root = inFrame ? document.body : target;
          return JSON.stringify({ comments: root ? read(root) : [], more: waiting(more).length > 0 });
        },
        // Asks for more comments; whether there was something to ask.
        more: function () {
          var found = waiting(more);
          if (!found.length) { return false; }
          found[found.length - 1].scrollIntoView({ block: 'center' });
          found[found.length - 1].click();
          return true;
        },
        // Opens replies that are folded away.
        unfold: function () {
          waiting(replies).slice(0, 25).forEach(function (element) {
            if (!element.dataset.nobuUnfolded) { element.dataset.nobuUnfolded = '1'; element.click(); }
          });
        }
      };

      // Comment services show theirs in a frame, which the page can't read: the frame tells the app itself.
      if (inFrame) {
        var sent = '';
        var turns = 0;
        var timer = setInterval(function () {
          turns += 1;
          if (turns > 60) { clearInterval(timer); }
          var json = document.body ? window.nobuComments.read() : '';
          if (json && json !== sent && JSON.parse(json).comments.length) {
            sent = json;
            window.webkit.messageHandlers.nobuComments.postMessage(json);
          }
        }, 1000);
      }
    })();
    """#
}
