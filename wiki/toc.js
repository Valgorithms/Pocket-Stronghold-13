// Populate the sidebar
//
// This is a script, and not included directly in the page, to control the total size of the book.
// The TOC contains an entry for each page, so if each page includes a copy of the TOC,
// the total size of the page becomes O(n**2).
class MDBookSidebarScrollbox extends HTMLElement {
    constructor() {
        super();
    }
    connectedCallback() {
        this.innerHTML = '<ol class="chapter"><li class="chapter-item expanded affix "><a href="index.html">Welcome</a></li><li class="chapter-item expanded affix "><li class="part-title">Getting started</li><li class="chapter-item expanded "><a href="getting-started/how-to-play.html">How to Play</a></li><li class="chapter-item expanded "><a href="getting-started/lobby.html">The Lobby and Your Fortress</a></li><li class="chapter-item expanded "><a href="getting-started/character-settings.html">Your Character and Settings</a></li><li class="chapter-item expanded "><a href="getting-started/worlds.html">Worlds and the World Designer</a></li><li class="chapter-item expanded "><a href="getting-started/embark.html">Embarking</a></li><li class="chapter-item expanded "><a href="getting-started/adventure.html">Adventure Mode</a></li><li class="chapter-item expanded "><a href="getting-started/camera-and-discord.html">2.5D View and Discord Play</a></li><li class="chapter-item expanded affix "><li class="part-title">The fortress</li><li class="chapter-item expanded "><a href="fortress/fortress-window.html">The Fortress Window</a></li><li class="chapter-item expanded "><a href="fortress/titles-wealth.html">Titles, Wealth and Migrants</a></li><li class="chapter-item expanded "><a href="fortress/positions.html">Positions and the Mayor</a></li><li class="chapter-item expanded "><a href="fortress/burrows-alerts.html">Burrows and Alerts</a></li><li class="chapter-item expanded "><a href="fortress/job-board.html">Job Board and Work Orders</a></li><li class="chapter-item expanded "><a href="fortress/work-details.html">Work Details and the Dwarf AI</a></li><li class="chapter-item expanded "><a href="fortress/ada.html">Ada and the Dwarves Nobody Plays</a></li><li class="chapter-item expanded "><a href="fortress/making-things.html">Making Things</a></li><li class="chapter-item expanded "><a href="fortress/crafts.html">Crafts</a></li><li class="chapter-item expanded "><a href="fortress/clothes.html">Clothes</a></li><li class="chapter-item expanded "><a href="fortress/stockpiles.html">Stockpiles, Taverns and Temples</a></li><li class="chapter-item expanded "><a href="fortress/guilds-libraries.html">Guilds and Libraries</a></li><li class="chapter-item expanded "><a href="fortress/statues-museums.html">Statues, Trophies and Museums</a></li><li class="chapter-item expanded "><a href="fortress/seasons-food.html">Seasons and Food</a></li><li class="chapter-item expanded "><a href="fortress/storeys.html">Storeys: Caves and Hills</a></li><li class="chapter-item expanded "><a href="fortress/mechanisms.html">Mechanisms and Minecarts</a></li><li class="chapter-item expanded "><a href="fortress/water.html">Water, Magma and Pumps</a></li><li class="chapter-item expanded "><a href="fortress/power.html">Wind and Water Power</a></li><li class="chapter-item expanded "><a href="fortress/animals.html">Animals</a></li><li class="chapter-item expanded "><a href="fortress/fishing.html">Fishing</a></li><li class="chapter-item expanded "><a href="fortress/hunting.html">Hunting</a></li><li class="chapter-item expanded affix "><li class="part-title">Your dwarf</li><li class="chapter-item expanded "><a href="dwarf/skills-quality.html">Skills and Item Quality</a></li><li class="chapter-item expanded "><a href="dwarf/needs-focus.html">Personality, Needs and Focus</a></li><li class="chapter-item expanded "><a href="dwarf/sleep-rooms.html">Sleep and Rooms</a></li><li class="chapter-item expanded "><a href="dwarf/stress-moods.html">Stress and Strange Moods</a></li><li class="chapter-item expanded "><a href="dwarf/relationships.html">Friends, Grudges and Marriage</a></li><li class="chapter-item expanded "><a href="dwarf/families.html">Families and Children</a></li><li class="chapter-item expanded "><a href="dwarf/health.html">Health and Healing</a></li><li class="chapter-item expanded affix "><li class="part-title">Defence and danger</li><li class="chapter-item expanded "><a href="defence/squads.html">Squads</a></li><li class="chapter-item expanded "><a href="defence/threats.html">Raids, Sieges and Beasts</a></li><li class="chapter-item expanded "><a href="defence/evil-lands.html">Evil Lands</a></li><li class="chapter-item expanded "><a href="defence/siege-engines.html">Ballistas and Catapults</a></li><li class="chapter-item expanded "><a href="defence/justice.html">Justice</a></li><li class="chapter-item expanded affix "><li class="part-title">Trade</li><li class="chapter-item expanded "><a href="trade/caravans.html">Caravans and Trade</a></li><li class="chapter-item expanded affix "><li class="part-title">About this wiki</li><li class="chapter-item expanded "><a href="contributing.html">Editing the Wiki</a></li></ol>';
        // Set the current, active page, and reveal it if it's hidden
        let current_page = document.location.href.toString().split("#")[0].split("?")[0];
        if (current_page.endsWith("/")) {
            current_page += "index.html";
        }
        var links = Array.prototype.slice.call(this.querySelectorAll("a"));
        var l = links.length;
        for (var i = 0; i < l; ++i) {
            var link = links[i];
            var href = link.getAttribute("href");
            if (href && !href.startsWith("#") && !/^(?:[a-z+]+:)?\/\//.test(href)) {
                link.href = path_to_root + href;
            }
            // The "index" page is supposed to alias the first chapter in the book.
            if (link.href === current_page || (i === 0 && path_to_root === "" && current_page.endsWith("/index.html"))) {
                link.classList.add("active");
                var parent = link.parentElement;
                if (parent && parent.classList.contains("chapter-item")) {
                    parent.classList.add("expanded");
                }
                while (parent) {
                    if (parent.tagName === "LI" && parent.previousElementSibling) {
                        if (parent.previousElementSibling.classList.contains("chapter-item")) {
                            parent.previousElementSibling.classList.add("expanded");
                        }
                    }
                    parent = parent.parentElement;
                }
            }
        }
        // Track and set sidebar scroll position
        this.addEventListener('click', function(e) {
            if (e.target.tagName === 'A') {
                sessionStorage.setItem('sidebar-scroll', this.scrollTop);
            }
        }, { passive: true });
        var sidebarScrollTop = sessionStorage.getItem('sidebar-scroll');
        sessionStorage.removeItem('sidebar-scroll');
        if (sidebarScrollTop) {
            // preserve sidebar scroll position when navigating via links within sidebar
            this.scrollTop = sidebarScrollTop;
        } else {
            // scroll sidebar to current active section when navigating via "next/previous chapter" buttons
            var activeSection = document.querySelector('#sidebar .active');
            if (activeSection) {
                activeSection.scrollIntoView({ block: 'center' });
            }
        }
        // Toggle buttons
        var sidebarAnchorToggles = document.querySelectorAll('#sidebar a.toggle');
        function toggleSection(ev) {
            ev.currentTarget.parentElement.classList.toggle('expanded');
        }
        Array.from(sidebarAnchorToggles).forEach(function (el) {
            el.addEventListener('click', toggleSection);
        });
    }
}
window.customElements.define("mdbook-sidebar-scrollbox", MDBookSidebarScrollbox);
