/*
 * Pocket Stronghold 13 Wiki Navigation & Wayfinding
 * Pure client-side enhancements over stock mdBook HTML (zero preprocessors needed):
 *  - Sidebar quick-search button and website/roadmap links
 *  - Breadcrumb trail derived from SUMMARY.md
 *  - Sticky right-hand "On this page" table of contents with scroll-spy
 *  - Section footer listing sibling guides
 *  - Progressive callout boxes from Tip/Note/Warning/Danger blockquotes
 *  - Responsive scroll wrappers around content tables
 */
(function () {
    "use strict";

    var main = document.querySelector("#content > main");
    if (!main) return;

    /* 1. Wrap tables for horizontal scroll on narrow screens */
    main.querySelectorAll("table").forEach(function (table) {
        if (table.parentElement && table.parentElement.classList.contains("ps13-table-wrap")) return;
        var wrap = document.createElement("div");
        wrap.className = "ps13-table-wrap";
        table.parentElement.insertBefore(wrap, table);
        wrap.appendChild(table);
    });

    /* 2. Upgrade blockquotes starting with Tip/Note/Warning/Danger into callouts */
    var calloutMap = {
        "tip:": { cls: "ps13-callout-tip", label: "Tip" },
        "note:": { cls: "ps13-callout-note", label: "Note" },
        "warning:": { cls: "ps13-callout-warn", label: "Warning" },
        "danger:": { cls: "ps13-callout-danger", label: "Danger" }
    };
    main.querySelectorAll("blockquote").forEach(function (bq) {
        var firstP = bq.querySelector(":scope > p:first-child");
        if (!firstP) return;
        var strong = firstP.querySelector(":scope > strong:first-child");
        if (!strong) return;
        var key = strong.textContent.trim().toLowerCase();
        var spec = calloutMap[key];
        if (!spec) return;
        var box = document.createElement("aside");
        box.className = "ps13-callout " + spec.cls;
        var title = document.createElement("div");
        title.className = "ps13-callout-title";
        title.textContent = spec.label;
        box.appendChild(title);
        strong.remove();
        if (firstP.firstChild && firstP.firstChild.nodeType === 3) {
            firstP.firstChild.textContent = firstP.firstChild.textContent.replace(/^\s+/, "");
        }
        while (bq.firstChild) {
            box.appendChild(bq.firstChild);
        }
        bq.parentElement.replaceChild(box, bq);
    });

    /* 3. Create sticky On-This-Page TOC container and section footer */
    if (!document.querySelector(".sidetoc")) {
        var sidetoc = document.createElement("div");
        sidetoc.className = "sidetoc";
        var tocTitle = document.createElement("div");
        tocTitle.className = "pagetoc-title";
        tocTitle.textContent = "On this page";
        var tocNav = document.createElement("nav");
        tocNav.className = "pagetoc";
        tocNav.setAttribute("aria-label", "On this page");
        sidetoc.appendChild(tocTitle);
        sidetoc.appendChild(tocNav);
        main.insertBefore(sidetoc, main.firstChild);
    }

    if (!document.getElementById("subpage-footer")) {
        var footer = document.createElement("footer");
        footer.id = "subpage-footer";
        footer.style.display = "none";
        var label = document.createElement("p");
        footer.appendChild(label);
        main.appendChild(footer);
    }

    function updateActiveToc() {
        var headers = main.querySelectorAll("h2 a.header, h3 a.header");
        var pagetoc = document.querySelector(".pagetoc");
        if (!pagetoc || !pagetoc.children.length) return;
        var current = null;
        var offset = window.scrollY + 90;
        headers.forEach(function (el) {
            if (el.href && el.getBoundingClientRect().top + window.scrollY <= offset) {
                current = el;
            }
        });
        Array.prototype.forEach.call(pagetoc.children, function (link) {
            link.classList.toggle("active", Boolean(current && current.href === link.href));
        });
    }

    window.addEventListener("load", function () {
        var root = typeof path_to_root === "string" ? path_to_root : "";
        var active = document.querySelector(".chapter li a.active");

        if (active) {
            active.scrollIntoView({ behavior: "auto", block: "center", inline: "nearest" });
        }

        /* 4. Sidebar quick-search button and site links */
        var scrollbox = document.querySelector("#sidebar .sidebar-scrollbox");
        var searchToggle = document.getElementById("search-toggle");
        if (scrollbox && searchToggle && !document.querySelector(".ps13-sidebar-search")) {
            var btn = document.createElement("button");
            btn.type = "button";
            btn.className = "ps13-sidebar-search";
            btn.textContent = "Search the wiki";
            var kbd = document.createElement("kbd");
            kbd.textContent = "S";
            btn.appendChild(kbd);
            btn.addEventListener("click", function () {
                var wrapper = document.getElementById("search-wrapper");
                if (wrapper && wrapper.classList.contains("hidden")) searchToggle.click();
                var bar = document.getElementById("searchbar");
                if (bar) bar.focus();
            });
            scrollbox.insertBefore(btn, scrollbox.firstChild);
        }

        if (scrollbox && !document.querySelector(".ps13-sidebar-links")) {
            var links = document.createElement("div");
            links.className = "ps13-sidebar-links";
            var siteLink = document.createElement("a");
            siteLink.href = root + "../index.html";
            siteLink.textContent = "Website";
            var roadmapLink = document.createElement("a");
            roadmapLink.href = root + "../roadmap.html";
            roadmapLink.textContent = "Roadmap";
            links.appendChild(siteLink);
            links.appendChild(roadmapLink);
            scrollbox.appendChild(links);
        }

        /* 5. Breadcrumbs and sibling section footer derived from SUMMARY.md */
        var home = document.querySelector(".chapter > li.chapter-item > a");
        var activeItem = active ? active.closest("li.chapter-item") : null;
        var partTitle = null;
        var siblings = [];

        if (activeItem) {
            var cursor = activeItem.previousElementSibling;
            while (cursor) {
                if (cursor.classList.contains("part-title")) {
                    partTitle = cursor.textContent.trim();
                    break;
                }
                if (cursor.classList.contains("chapter-item")) {
                    var prevLink = cursor.querySelector(":scope > a");
                    if (prevLink) siblings.unshift(prevLink);
                }
                cursor = cursor.previousElementSibling;
            }
            siblings.push(active);
            cursor = activeItem.nextElementSibling;
            while (cursor && !cursor.classList.contains("part-title")) {
                if (cursor.classList.contains("chapter-item")) {
                    var nextLink = cursor.querySelector(":scope > a");
                    if (nextLink) siblings.push(nextLink);
                }
                cursor = cursor.nextElementSibling;
            }
        }

        if (active && home && active !== home && !document.querySelector(".ps13-trail")) {
            var trail = document.createElement("nav");
            trail.className = "ps13-trail";
            trail.setAttribute("aria-label", "Breadcrumb");

            var homeLink = document.createElement("a");
            homeLink.href = home.href;
            homeLink.textContent = "Wiki";
            trail.appendChild(homeLink);

            var appendDivider = function () {
                var sep = document.createElement("span");
                sep.className = "ps13-trail-divider";
                sep.setAttribute("aria-hidden", "true");
                sep.textContent = "\u203A";
                trail.appendChild(sep);
            };

            if (partTitle) {
                appendDivider();
                var partSpan = document.createElement("span");
                partSpan.textContent = partTitle;
                trail.appendChild(partSpan);
            }

            appendDivider();
            var here = document.createElement("span");
            here.setAttribute("aria-current", "page");
            here.textContent = active.textContent.trim();
            trail.appendChild(here);

            var sidetocEl = main.querySelector(":scope > .sidetoc");
            main.insertBefore(trail, sidetocEl ? sidetocEl.nextSibling : main.firstChild);
        }

        var footerEl = document.getElementById("subpage-footer");
        if (footerEl && active && home && active !== home && partTitle && siblings.length > 1) {
            footerEl.querySelector("p").textContent = "More in " + partTitle;
            var ul = document.createElement("ul");
            siblings.forEach(function (srcLink) {
                var li = document.createElement("li");
                var a = document.createElement("a");
                a.href = srcLink.href;
                a.textContent = srcLink.textContent.trim();
                if (srcLink === active) {
                    a.setAttribute("aria-current", "page");
                }
                li.appendChild(a);
                ul.appendChild(li);
            });
            footerEl.appendChild(ul);
            footerEl.style.display = "block";
        }

        /* 6. Populate On-This-Page TOC */
        var sidetocBox = document.querySelector(".sidetoc");
        var pagetoc = document.querySelector(".pagetoc");
        var headers = main.querySelectorAll("h2 a.header, h3 a.header");
        if (sidetocBox && pagetoc) {
            if (headers.length < 2) {
                sidetocBox.style.display = "none";
            } else {
                headers.forEach(function (el) {
                    if (!el.href) return;
                    var link = document.createElement("a");
                    link.href = el.href;
                    link.textContent = el.textContent.trim();
                    if (el.parentElement && el.parentElement.tagName === "H3") {
                        link.style.paddingLeft = "1.25rem";
                    }
                    pagetoc.appendChild(link);
                });
                updateActiveToc();
            }
        }
    });

    window.addEventListener("scroll", updateActiveToc, { passive: true });
})();
