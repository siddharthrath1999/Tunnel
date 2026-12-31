#!/usr/bin/env python3
"""Makes the website's guides (site/guides): one page for every place films can live, one about names, and the page
that lists them. Their words are here; the bar at the top, the footer and the icons come from the install guide's page,
so there's one of each to keep. Their films and pictures are the app itself (site/assets/guides):

  scripts/make-library-pictures.sh guides && scripts/make-demos.sh guides   the films, and the pictures of the steps
  scripts/make-guides.py          write the pages
  scripts/make-guides.py --check  say whether they're up to date

In the words, [[…]] is something to click, and `…` something to type. What other companies' apps call things was read in
their own help pages (December 2026), which each guide links to. What hasn't been tried is said (`tried`).
"""
import html, pathlib, re, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SITE = ROOT / "site"
install = (SITE / "install" / "index.html").read_text()
MARKS = "      <p>The names and icons of Google Drive, OneDrive, Dropbox, iCloud Drive, Box and Proton Drive belong to their owners. Tunnel isn’t affiliated with, certified or endorsed by any of them; they’re here only to say what Tunnel works with.</p>\n"
ISSUES = "https://github.com/siddharthrath1999/Tunnel/issues/new/choose"


def words(text):
    text = re.sub(r"\[\[(.+?)\]\]", r'<span class="ui">\1</span>', text.replace(" & ", " &amp; "))
    return re.sub(r"`(.+?)`", r"<code>\1</code>", text)


def part(start, end, up):
    return re.search(re.escape(start) + ".*?" + re.escape(end), install, re.S).group(0).replace('"../', f'"{up}')


# ---------- What several guides say ----------

ADD = ("Open Add Films and Shows", "Click [[Add Films and Shows]] at the foot of Tunnel’s sidebar. Every place films can live is on that page.")
ALLOW = "macOS may ask whether Tunnel may use files managed by {0}. Say [[Allow]]: without it, Tunnel can’t see your films."
PASSWORD = ("Tunnel never sees your {0} password", "You sign in to {0}’s own app. Tunnel only plays from the folder it keeps on your Mac, so there’s no account to link and nothing to pay.")
CLOSED = ("What if {0} isn’t running?", "Your films stay in the library. When you play one, Tunnel says that {0} isn’t open and offers to open it.")
SMALL = ("A small cloud on the poster", "It tells you at a glance that a film lives in the cloud. Open the poster and it says which one.")
UNSEEN = ("A film isn’t in the library. Why?", "Control-click the folder in the sidebar and choose [[Look Through Again]]. If it still isn’t there, check that it’s a kind of file <a href=\"../../#formats\">Tunnel plays</a>. Films Tunnel couldn’t name wait on a page called [[Needs a Look]], and <a href=\"../names/\">a clearer name</a> helps.")
TROUBLE = ("Something else?", f"<a href=\"{ISSUES}\">Tell us what happened</a> on GitHub, or write to <!--email_off--><a href=\"mailto:hello@tunnellabs.online\">hello@tunnellabs.online</a><!--/email_off-->. It helps to say which place, and what Tunnel said.")


def fill(pair, name):
    return tuple(text.format(name) for text in pair)


def cloud(slug, name, maker, site, site_name, lede, plays, app, sign_in, choose, know, asks, alt, tried=None, more=()):
    return dict(slug=slug, name=name, group="In the cloud", icon=slug + (".svg" if slug == "proton-drive" else ".png"), title=f"Films from {name}.", lede=lede,
                facts=[("You need", app), ("Playing", plays), ("Your password", f"Stays with {maker}")],
                film=(slug, alt), tried=tried,
                steps=[(f"Get {name}’s own Mac app", f"It’s free, from <a href=\"{site}\">{site_name}</a>. Open what you downloaded and follow it. If you use {name} on this Mac already, go on to step 3.", None),
                       ("Open it and sign in", sign_in, None),
                       (f"In Tunnel, choose {name}", f"Click [[Add Films and Shows]] at the foot of the sidebar, then [[{name}]]. If {name} isn’t on this Mac yet, the same button shows these steps, and ticks each one as you finish it.", (slug + "-1", f"Tunnel’s page Add Films and Shows, with the pointer on {name}")),
                       ("Choose the folder with your films", choose, (slug + "-2", f"{name} is here: both steps are ticked, and Choose a Folder waits")), *more],
                know=[fill(PASSWORD, name)] + know + ([] if more else [SMALL]), asks=asks + [UNSEEN, TROUBLE])


GUIDES = [
    dict(slug="folder", name="Folders on your Mac", group="On your Mac", icon="folder.svg", title="Films on this Mac.",
         lede="The simplest place of all. Show Tunnel a folder, and the films in it turn into a library with posters and stories.",
         facts=[("You need", "Any folder with films or shows in it"), ("Playing", "Starts at once"), ("Your files", "Stay where they are, untouched")],
         film=("folder", "Tunnel’s library: Add Films and Shows is clicked, then Folder on This Mac, and the films stand there with their posters"),
         steps=[("Any folder will do", "Movies, Downloads, one on your Desktop. Tunnel looks through the folders inside it too, so there’s nothing to tidy up first.", None),
                (*ADD, ("folder-1", "The pointer on Add Films and Shows, at the foot of the sidebar")),
                ("Choose Folder on This Mac", "Pick your folder in the window that opens, then press [[Add]]. Or skip both steps: drag the folder from Finder onto Tunnel’s window.", ("folder-2", "The pointer on Folder on This Mac")),
                ("That’s it", "Your films appear in a moment. Tunnel asks once whether it may fetch their posters and stories, and new films you put in the folder turn up by themselves.", None)],
         know=[("Nothing is moved or copied", "Tunnel keeps its own small list of what’s there and where you stopped. It never changes a file."),
               ("As many folders as you like", "Add them one after another. They all sit on the same shelf."),
               ("Only want to watch one film?", "Drag it onto Tunnel, or choose [[File › Open…]]. It doesn’t have to be in the library."),
               ("Taking a folder out again", "Control-click it in the sidebar and choose [[Remove]]. The films themselves stay where they are.")],
         asks=[("macOS asks about my Documents or Downloads folder.", "It asks once for each app that wants to look into those. Say [[Allow]]. If you said no before, change it in [[System Settings › Privacy & Security › Files & Folders]]."),
               ("A film has the wrong poster.", "Control-click it and choose [[Fix the Match…]], then pick the right one. <a href=\"../names/\">Good names</a> make that rare."), UNSEEN, TROUBLE]),

    dict(slug="external-drive", name="External drives", group="On your Mac", icon="drive.svg", title="Films on a drive.",
         lede="A drive in a drawer is a fine place for films. Tunnel remembers what’s on it, even while it’s unplugged.",
         facts=[("You need", "A drive that opens in Finder"), ("Playing", "Starts at once"), ("Unplugged", "Its films wait in your library")],
         film=("external-drive", "Tunnel’s library: Add Films and Shows is clicked, then the drive by its name, and its films join the library"),
         steps=[("Plug it in", "Wait until it shows in Finder. Drives made for Windows work too: Tunnel only reads.", None),
                ("In Tunnel, choose your drive", "Click [[Add Films and Shows]] at the foot of the sidebar. Your drive is there by its name.", ("external-drive-1", "The pointer on the drive, on the page Add Films and Shows")),
                ("Choose the folder, or take it all", "Pick the folder with your films, or press [[Add]] straight away for everything on the drive.", None),
                ("Unplug it whenever you like", "Eject it in Finder first, as always. Its films stay in your library in grey, and Tunnel tells you which drive to plug in when you want one.", ("@shots/drive-away", "Tunnel asks for the drive Film Archive, which holds Northbound"))],
         know=[("Known by itself, not by its place", "Another port, another cable, another day: Tunnel knows the drive again."),
               ("Your place is kept", "Stop halfway, unplug, plug in next week, and carry on from there."),
               ("A sleeping drive", "Some drives rest after a while. The first film then takes a few seconds, while it wakes up.")],
         asks=[("My drive isn’t on the page.", "Is it in Finder? If not, macOS can’t see it either: try another cable or port. If it is, wait a few seconds. The page looks again by itself."),
               ("macOS asks about files on a removable volume.", "Say [[Allow]]. If you said no before, change it in [[System Settings › Privacy & Security › Files & Folders]]."), UNSEEN, TROUBLE]),

    cloud("google-drive", "Google Drive", "Google", "https://www.google.com/drive/download/", "google.com/drive/download",
          "Watch what’s in your Google Drive without downloading it first. It starts in moments, and the rest comes in as you watch.",
          "Starts in moments, comes in as you watch", "Google Drive for desktop, a free app",
          "Use the Google account that has your films. Google Drive then stands in Finder’s sidebar. If it asks how to keep your files, [[Stream files]] leaves them in the cloud and takes almost no room. [[Mirror files]] keeps a copy of everything on your Mac.",
          "Your own files are in the folder called My Drive. Pick the folder with your films and press [[Add]]. " + ALLOW.format("Google Drive"),
          [("Only what you watch comes down", "Tunnel never fetches a film by itself. It shows its poster and story, and leaves the film in the cloud until you press play."),
           ("For a train or a plane", "In Finder, Control-click the film, then [[Offline access › Available offline]]. It plays from your Mac then."),
           ("A big film needs a quick line", "Tunnel always plays the film as it is, at its full quality. If your connection is slower than the film, it stops now and then to let it catch up.")],
          [fill(CLOSED, "Google Drive"), ("Do I need the browser?", "No. Once the app is signed in, everything happens in Tunnel."),
           ("Where can I read more about Google’s app?", "On Google’s page about <a href=\"https://support.google.com/drive/answer/13401938\">streaming and mirroring files</a>.")],
          "Tunnel’s steps for adding Google Drive tick themselves off, one after another, until Choose a Folder waits",
          more=[("Press play", "Your films stand on the shelf with all the others. A small cloud on the poster tells you which ones live there, and an open poster says Google Drive.", ("google-drive-3", "Tunnel’s films, some with a small cloud on the poster. The one that’s open says Google Drive"))]),

    cloud("dropbox", "Dropbox", "Dropbox", "https://www.dropbox.com/install", "dropbox.com/install",
          "Films in your Dropbox start in moments, and the rest comes in as you watch.",
          "Starts in moments, comes in as you watch", "Dropbox’s Mac app, free",
          "Use the account that has your films. Dropbox then stands in Finder’s sidebar.",
          "Pick the folder in your Dropbox and press [[Add]]. " + ALLOW.format("Dropbox"),
          [("Only what you watch comes down", "Tunnel never fetches a film by itself. The film stays in Dropbox until you press play."),
           ("For a train or a plane", "In Finder, Control-click the film and choose [[Make available offline]]. A green tick says it’s on your Mac."),
           ("Jumping ahead", "A jump to a part that isn’t here yet takes a few seconds, while Dropbox brings it in.")],
          [fill(CLOSED, "Dropbox"), ("Where can I read more about Dropbox’s app?", "On Dropbox’s page about <a href=\"https://help.dropbox.com/sync/access-files-offline\">keeping files on your Mac</a>.")],
          "Tunnel’s steps for adding Dropbox tick themselves off, one after another, until Choose a Folder waits"),

    cloud("onedrive", "OneDrive", "Microsoft", "https://www.microsoft.com/microsoft-365/onedrive/download", "microsoft.com",
          "OneDrive works a little differently: it brings the whole film to your Mac first, and then it plays.",
          "Once the whole film is here", "Microsoft’s OneDrive app, free",
          "Use the Microsoft account that has your films. OneDrive then stands in Finder’s sidebar.",
          "Pick the folder in your OneDrive and press [[Add]]. " + ALLOW.format("OneDrive"),
          [("Why the wait?", "OneDrive’s Mac app only hands over whole films. Tunnel can’t change that, so it shows how much is here and plays the moment all of it is."),
           ("Skip the wait", "Before film night, Control-click the film in Finder and choose [[Always Keep on This Device]]. In the evening it starts at once."),
           ("Room on your Mac", "A film needs its full size free. If there isn’t enough, Tunnel tells you before OneDrive starts.")],
          [("How long does it take?", "As long as downloading the film would. The second time it starts at once, for as long as macOS keeps it here."), fill(CLOSED, "OneDrive"),
           ("Where can I read more about OneDrive’s app?", "On Microsoft’s page about <a href=\"https://support.microsoft.com/en-us/onedrive/save-disk-space-with-onedrive-files-on-demand-for-mac\">Files On-Demand on a Mac</a>.")],
          "Tunnel’s steps for adding OneDrive tick themselves off, one after another, until Choose a Folder waits"),

    dict(slug="icloud-drive", name="iCloud Drive", group="In the cloud", icon="icloud-drive.png", title="Films from iCloud Drive.",
         lede="It’s part of your Mac already. There’s no app to get, only a folder to choose.",
         facts=[("You need", "iCloud Drive switched on"), ("Playing", "At once, if the film is on your Mac"), ("Your password", "Stays with Apple")],
         film=("icloud-drive", "Tunnel’s two steps for iCloud Drive: turn it on, and choose the folder"),
         tried="We haven’t yet tried a film that was only in iCloud and not on the Mac. It should come down first, and then play.",
         steps=[("See that iCloud Drive is on", "Open [[System Settings]], click your name, then [[iCloud]], then [[Drive]].", None),
                ("Put your films in it", "In Finder, click [[iCloud Drive]] in the sidebar, make a folder there, and drag your films in. Mind the room: iCloud’s free plan holds 5 GB, about one film.", None),
                ("In Tunnel, choose iCloud Drive", "Click [[Add Films and Shows]] at the foot of the sidebar, then [[iCloud Drive]].", ("icloud-drive-1", "Tunnel’s page Add Films and Shows, with the pointer on iCloud Drive")),
                ("Choose the folder with your films", "Pick it and press [[Add]]. " + ALLOW.format("iCloud Drive"), ("icloud-drive-2", "iCloud Drive is here, and Choose a Folder waits"))],
         know=[("Keep a film on your Mac", "In Finder, Control-click it and choose [[Keep Downloaded]]. It plays at once then, and without a connection."),
               ("Why a film can leave your Mac", "With [[Optimize Mac Storage]] on, macOS keeps older files only in iCloud when room runs short. They come back when you open them."), SMALL],
         asks=[("My Desktop and Documents are in iCloud too.", "Then folders on them count as iCloud Drive. Add them the same way."),
               ("Where can I read more?", "On Apple’s page about <a href=\"https://support.apple.com/guide/mac-help/work-with-folders-and-files-in-icloud-drive-mchl1a02d711/mac\">files in iCloud Drive</a>."), UNSEEN, TROUBLE]),

    cloud("box", "Box", "Box", "https://www.box.com/resources/downloads", "box.com",
          "Box keeps its folder on your Mac through its own app, Box Drive, and Tunnel plays from there.",
          "Depends on Box’s app", "Box Drive, Box’s own Mac app",
          "Use the account that has your films. Box then stands in Finder’s sidebar.",
          "Pick the folder in your Box and press [[Add]]. " + ALLOW.format("Box"),
          [("Keep a folder on your Mac", "In Finder, Control-click the folder and choose to keep it offline. Its films play from your Mac then. Box does this for whole folders, not for single films.")],
          [fill(CLOSED, "Box"), ("Where can I read more about Box’s app?", "On Box’s page about <a href=\"https://support.box.com/hc/en-us/articles/360043697574-Making-Content-Available-Offline\">making content available offline</a>.")],
          "Tunnel’s steps for adding Box tick themselves off, one after another, until Choose a Folder waits",
          tried="We haven’t tried Box with a real account yet. It keeps its folder the way the others do, so it should work, but a film may need to come down first."),

    cloud("proton-drive", "Proton Drive", "Proton", "https://proton.me/drive/download", "proton.me/drive/download",
          "Proton Drive keeps its folder on your Mac through its own app, and Tunnel plays from there.",
          "Depends on Proton’s app", "Proton Drive’s Mac app",
          "Use the account that has your films. Proton Drive then stands in Finder’s sidebar.",
          "Pick the folder in your Proton Drive and press [[Add]]. " + ALLOW.format("Proton Drive"),
          [("The cloud beside a name in Finder", "It means that file is only in the cloud. Open or download it once in Finder, and it stays on your Mac until room runs short.")],
          [fill(CLOSED, "Proton Drive"), ("Where can I read more about Proton’s app?", "On Proton’s page about <a href=\"https://proton.me/support/proton-drive-macos-on-demand-sync\">on-demand sync</a>.")],
          "Tunnel’s steps for adding Proton Drive, ticked off until Choose a Folder waits",
          tried="We haven’t tried Proton Drive with a real account yet. It keeps its folder the way the others do, so it should work, but a film may need to come down first."),

    dict(slug="nas", name="A NAS or shared folder", group="On your network and the web", icon="nas.svg", title="Films from a NAS or another computer.",
         lede="A NAS is a box of drives that everyone at home can use, made by Synology, QNAP and others. Another Mac or a Windows PC can share a folder in the same way.",
         facts=[("You need", "Both on the same network at home"), ("Have ready", "A name and password for that NAS or computer"), ("Playing", "Straight from there, nothing is copied")],
         film=("nas", "Tunnel’s window for a NAS or shared folder: Living Room NAS is found on the network, and Connect is clicked"),
         tried="We’ve checked this with a stand-in on one Mac, not yet with a real NAS.",
         steps=[("Switch sharing on, where the films are", "Most NAS boxes share from the start. Here’s where to look:", "sharing"),
                ("In Tunnel, choose NAS or Shared Folder", "Click [[Add Films and Shows]] at the foot of the sidebar, then [[NAS or Shared Folder]]. macOS asks whether Tunnel may look for devices on your network. Say [[Allow]].", ("nas-1", "The pointer on NAS or Shared Folder")),
                ("Pick yours, and press Connect", "It shows by its name. If it doesn’t, type its address: `nas.local`, or its number, such as `smb://192.168.1.20/Films`.", ("nas-2", "Living Room NAS and Office Mac, each with a Connect button, and a field for an address")),
                ("Sign in, once", "macOS asks for a name and password. It means the ones you use on the NAS or that computer, not your Apple Account. Let macOS remember them, and it won’t ask again.", None),
                ("Choose the folder with your films", "Pick the shared folder, then the one with your films, and press [[Add]].", None)],
         know=[("Tunnel never sees that password", "macOS does the connecting, in its own window, and keeps the password in your keychain."),
               ("When it’s off or asleep", "Its films stay in your library. Switch it on, and they play again."),
               ("Cable or Wi-Fi?", "Most films play well over Wi-Fi. A full 4K Blu-ray copy is happier when the NAS is on a cable and your Mac is near the router.")],
         asks=[("It isn’t on the list.", "Check that both are on the same network, and not one of them on a guest Wi-Fi. Then look in [[System Settings › Privacy & Security › Local Network]]: Tunnel should be on. You can always type the address, which the NAS’s own page or your router shows."),
               ("macOS says the name or password is wrong.", "Use an account made on the NAS or computer itself. For a Windows PC, that’s the account’s password, not the PIN you unlock it with."),
               ("Can I watch from outside my home?", "Shared folders are made for home. From elsewhere, use <a href=\"../server/\">SFTP</a> if your NAS offers it."), UNSEEN, TROUBLE]),

    dict(slug="server", name="An SFTP or FTP server", group="On your network and the web", icon="server.svg", title="Films from a server.",
         lede="For films on a computer you reach by its address: a NAS, a rented server, a machine in another room. SFTP and FTP are two ways to get at its files.",
         facts=[("You need", "Its address, your name and a password"), ("Which one?", "SFTP, if you can choose. It’s protected"), ("Playing", "Straight from there, nothing is copied")],
         film=("server", "Tunnel’s window for a server: the address, name and password are typed, the folder Films is chosen, and its films join the library"),
         tried="We’ve tried this with the SFTP server that’s part of macOS and with a public FTP server, not yet with a real one at home that wants a password.",
         steps=[("Switch it on, where the films are", "A rented server or a Linux computer usually has SFTP already. Elsewhere:", "sftp"),
                ("In Tunnel, choose Server", "Click [[Add Films and Shows]] at the foot of the sidebar, then [[Server]].", ("server-1", "The pointer on Server")),
                ("Type its address, your name and password", "The address can be short, like `nas.local`. For FTP, put `ftp://` in front. Tunnel can keep the password in your Mac’s keychain.", ("server-2", "The address nas.local, a name and a password, typed into Tunnel’s window")),
                ("Say yes to its fingerprint", "The first time, Tunnel shows the server’s fingerprint, a line of letters that only this server has. If it’s your own server at home, click [[Trust and Connect]]. If that line ever changes, Tunnel stops and tells you.", None),
                ("Choose the folder with your films", "Click your way to it, then [[Add This Folder]]. New films you put there turn up by themselves.", ("server-3", "The folders on the server, and Add This Folder"))],
         know=[("Tunnel only reads", "It has no way to change or delete anything on a server."),
               ("SFTP or FTP?", "SFTP is always protected. FTP can be, and Tunnel tries that first. If the server can’t, Tunnel says so and only goes on when you click [[Connect Anyway]]."),
               ("SSH keys and one-time codes", "If the server knows your Mac’s SSH key, leave the password empty. If it wants a code as well, Tunnel asks for it."),
               ("Far away is slower", "Every jump in a film travels to the server and back. At home you won’t notice. Across the world it takes some seconds.")],
         asks=[("There’s no server by that name.", "Check the address for a slip of the finger, and that your Mac is on the right network. The number, like `192.168.1.20`, works when the name doesn’t."),
               ("It uses another port.", "Add it after the address: `sftp://nas.local:2222`. Without one, Tunnel takes the usual: 22 for SFTP, 21 for FTP."),
               ("Is this the same as a NAS?", "Often it’s the same box, reached another way. At home, <a href=\"../nas/\">the shared folder</a> is easier. SFTP is for when that isn’t there, or for films far away."), UNSEEN, TROUBLE]),

    dict(slug="web-link", name="A web link", group="On your network and the web", icon="link.svg", title="Films from a web link.",
         lede="Paste a link to a film’s file, and watch it. No download, and nothing left behind on your Mac.",
         facts=[("You need", "A link to the file itself"), ("Playing", "Starts in moments, comes in as you watch"), ("Afterwards", "Tunnel forgets the link, not your place")],
         film=("web-link", "Tunnel’s window Open Web Link: a link is typed, and Play is clicked"),
         steps=[("Copy the link to the film", "Where there’s a Download button, Control-click it and choose [[Copy Link]]. A good link often ends in the film’s kind of file, like `.mkv` or `.mp4`.", None),
                ("Open the window for it", "Choose [[File › Open Web Link…]] in Tunnel, or press ⌘U. It’s on the page Add Films and Shows as well.", None),
                ("Paste, and press Play", "The window stays until the film plays, so if something’s wrong with the link you can put it right there.", ("web-link-1", "A link in Tunnel’s window, with the pointer on Play"))],
         know=[("What works", "Links to a file: from your own server, a friend’s, or a site that lets you download films."),
               ("What doesn’t", "Pages you watch on, like YouTube’s or Netflix’s. They hold a player, not a file. Live streams don’t work either."),
               ("If it asks for a name and password", "Tunnel asks you only when the server does, and keeps neither."),
               ("Not in the library", "A film from a link plays, and Tunnel remembers where you stopped. For films you want on the shelf, use one of the other places.")],
         asks=[("Tunnel says the link is a web page.", "Then it leads to a page about the film, not to the film. Look for a Download button there and copy that link."),
               ("It worked yesterday and doesn’t today.", "Many sites make links that run out. Fetch a new one from the same place: Tunnel still knows where you stopped."),
               ("The link begins with http, without the s.", "Such links aren’t protected on the way, so Tunnel only plays them from your own network at home."), TROUBLE]),

    dict(slug="names", name="Names Tunnel understands", group="Good to know", icon=None, title="Names Tunnel understands.",
         lede="Tunnel reads a film’s name to find its poster and story. It copes with most names as they are. These always work.",
         facts=[("For a film", "Its title, then the year"), ("For an episode", "The show, then S01E02"), ("Already a mess?", "Try it first. Most are fine")],
         film=("names", "The page Needs a Look: three titles with hopeless names, each with Tunnel’s best guess, and a click says yes"),
         steps=[("A film: title and year", "The year tells apart two films with the same name. A folder of its own is nice, not needed.", "film"),
                ("A show: seasons in folders", "What matters is the S01E02 in the name. `1x02` works too.", "show"),
                ("Subtitles: the film’s name again", "Put the file beside the film, with the language’s letters at the end. Tunnel offers it by itself.", "subtitles"),
                ("When Tunnel isn’t sure", "Those titles wait on a page called [[Needs a Look]], with Tunnel’s best guess. Say yes, or search for the right one yourself.", ("names-1", "A guess on the page Needs a Look, with the pointer on Yes"))],
         know=[("Extra words don’t matter", "Tunnel skips words like 1080p, BluRay or a group’s name in brackets."),
               ("Your own poster", "Put `poster.jpg` in the film’s folder, and `fanart.jpg` for the wide picture. They come before anything from the web."),
               ("NFO files", "If another app wrote `.nfo` files beside your films, Tunnel reads their titles and stories."),
               ("Renaming is safe", "Tunnel notices, and keeps your place in the film.")],
         asks=[("A film has the wrong poster.", "Control-click it and choose [[Fix the Match…]], then pick the right one. Tunnel remembers it."),
               ("Two versions of one film?", "Keep both, with the same title and year. They become <a href=\"../versions/\">one title with a small menu</a>."), TROUBLE]),

    dict(slug="versions", name="Versions, extras and series", group="Good to know", icon=None, title="One film, every version.",
         lede="Keep a film twice, its trailers and the films that follow it. Tunnel puts each where it belongs.",
         facts=[("Two versions of a film", "The same title and year"), ("Extras", "A folder called Trailers, for one"), ("A film series", "Tunnel finds it by itself")],
         film=("versions", "A film’s page: the menu beside Play lists its three versions, and further down is a row of trailers and deleted scenes"),
         steps=[("Two versions: the same title and year", "They become one title, on one drive or on several. What comes after the year is yours to choose, like the quality or the cut.", "versions"),
                ("Pick one beside Play", "[[Play]] takes the one you were watching, or the best picture within reach. The small menu beside it has the others, and Tunnel remembers what you pick. Episodes work the same way.", ("versions-1", "The menu beside Play, with three versions of a film")),
                ("Extras: a folder beside the film", "Folders called Trailers, Behind the Scenes, Deleted Scenes, Featurettes, Interviews or Extras work. So does an ending in the name, like `-trailer` or `-deleted`.", "extras"),
                ("A series has its own page", "With posters and details from the internet switched on, films of one series know each other. Click the series’ name on a film’s page. [[Play Next]] goes on where you are, and one quiet line says which films you don’t have.", ("series-1", "The page of a film series, with its films in order and Play Next")),
                ("Another poster, if you like", "Click [[Change Artwork…]] at the foot of a film’s page. Pick one from TMDB or any picture on your Mac. The first one is always the original, so you can go back.", ("artwork-1", "Change Artwork: the original poster and others to choose from"))],
         know=[("Subtitles belong to a file", "Two versions can differ by a second or two. Name each subtitle file after the version it’s for."),
               ("Your place in the film", "Each version keeps its own, as cuts have different lengths. Once you’ve watched one, the film counts as watched."),
               ("Your files stay as they are", "Tunnel moves, renames and deletes nothing, and a poster you choose isn’t written into your folders."),
               ("Series from NFO files", "If another app wrote the series into an `.nfo` file, Tunnel uses that, without the internet.")],
         asks=[("Two copies still show as two films.", "Give both the same title and the same year. Without a year, Tunnel can’t be sure they’re one film."),
               ("A trailer shows up as a film.", "Put it in a folder called Trailers inside the film’s own folder, or end its name with `-trailer`."),
               ("A film isn’t in its series.", "It may be matched with the wrong film. Control-click it and choose [[Fix the Match…]]."), TROUBLE]),

    dict(slug="tv", name="Watch on your TV", group="Good to know", icon=None, title="Watch on your TV.",
         lede="Send a film from your Mac to an Apple TV, or to a TV with AirPlay. Your Mac becomes the remote control.",
         facts=[("You need", "An Apple TV, or a TV with AirPlay"), ("Where", "Both on the same network at home"), ("Your Mac", "Stays on, with its lid open")],
         film=("tv", "A film plays in Tunnel. The pointer clicks the TV button, the film goes to the TV, and Tunnel’s window becomes its remote control"), shape="1600 / 670",
         steps=[("Start the film in Tunnel", "Play it on your Mac as always. You can send it to the TV at any moment.", None),
                ("Click the TV button", "It’s in the player’s controls. The A key does the same. Your Mac lists the TVs it can find: click yours.", ("tv-1", "The TV button in the player’s controls")),
                ("Say yes, if your Mac asks", "The TV fetches the film from Tunnel. If your Mac’s firewall is on, it may ask once whether Tunnel may accept connections. Click [[Allow]].", None),
                ("Your Mac is the remote now", "Play, jump, change the volume, skip the intro, start the next episode, or choose subtitles and sound. It all happens on the TV.", ("tv-2", "Tunnel’s window while a film is on the TV: its title and story, and the usual controls")),
                ("Come back when you like", "Click [[Play on This Mac]]. The film goes on here, at the same place.", None)],
         tried="This is new in 1.11. We’ve tried it in Apple’s own player on a Mac, but not yet on a real TV.",
         know=[("The picture stays as good as it is", "Films in H.264 and HEVC go over untouched, with HDR, Dolby Vision and Dolby Atmos. Your TV shows what it can. Anything a TV can’t read is converted while it plays."),
               ("It stays at home", "The film goes straight from your Mac to the TV, over your own network. Nothing is uploaded, and only that TV gets the address."),
               ("Sound the way you set it", "Dialogue Boost, Night Mode and Lip Sync go along. The film is then converted to surround sound a TV can play."),
               ("What stays on the Mac", "Playing faster or slower, stepping picture by picture, and picture in picture.")],
         asks=[("My TV isn’t in the list.", "Check that the TV and the Mac are on the same network, and that AirPlay is switched on in the TV’s settings. A VPN on the Mac can hide the TV too."),
               ("The TV is there, but the film doesn’t start.", "Open [[System Settings › Network › Firewall › Options]] and let Tunnel accept incoming connections. If your router keeps guests apart from everyone else, both have to be on the main network."),
               ("Subtitles look different on the TV.", "Text subtitles are shown in the TV’s own style. On an Apple TV you can change it in [[Settings › Accessibility › Subtitles & Captioning]]."),
               ("The film stopped when I closed the Mac.", "The Mac sends the film while you watch. Leave it on, with its lid open. Its screen may go dark."), TROUBLE]),
]

# ---------- Pictures made of words: where a switch is, and how files are laid out ----------

TABLES = {
    "sharing": [("Synology", "[[Control Panel › File Services › SMB]], then [[Enable SMB service]]"),
                ("QNAP", "[[Control Panel › Network & File Services]], then the one for Windows networking (SMB)"),
                ("Another Mac", "[[System Settings › General › Sharing]], switch on [[File Sharing]], and add the folder under its ⓘ"),
                ("A Windows PC", "Right-click the folder, [[Show more options › Give access to › Specific people]]")],
    "sftp": [("Synology", "[[Control Panel › File Services › FTP]], then [[Enable SFTP service]]"),
             ("QNAP", "[[Control Panel › Network & File Services › Telnet/SSH]], then [[Allow SSH connection]] and [[Enable SFTP]]. Only an administrator’s account can sign in"),
             ("Another Mac", "[[System Settings › General › Sharing]], then switch on [[Remote Login]]")],
}
TREES = {
    "film": [(0, "Films", 1), (1, "Northbound (2026)", 1), (2, "Northbound (2026).mkv", 0), (1, "Paper Moons (2024).mp4", 0)],
    "show": [(0, "Shows", 1), (1, "The Cartographers", 1), (2, "Season 1", 1), (3, "The Cartographers S01E01.mkv", 0), (3, "The Cartographers S01E02.mkv", 0), (2, "Season 2", 1)],
    "versions": [(0, "Northbound (2026)", 1), (1, "Northbound (2026) - 2160p HDR.mkv", 0), (1, "Northbound (2026) - 1080p.mkv", 0), (1, "Northbound (2026) - Extended Cut.mkv", 0)],
    "extras": [(0, "Northbound (2026)", 1), (1, "Northbound (2026).mkv", 0), (1, "Northbound (2026)-trailer.mkv", 0), (1, "Deleted Scenes", 1), (2, "The Dinner.mkv", 0), (1, "Behind the Scenes", 1), (2, "The Last Sleeper North.mkv", 0)],
    "subtitles": [(0, "Northbound (2026)", 1), (1, "Northbound (2026).mkv", 0), (1, "Northbound (2026).en.srt", 0), (1, "Northbound (2026).es.srt", 0)],
}


def picture(shown):
    if shown is None:
        return ""
    if isinstance(shown, str):
        if shown in TABLES:
            rows = "".join(f"<div><dt>{who}</dt><dd>{words(where)}</dd></div>" for who, where in TABLES[shown])
            return f'\n          <dl class="where">{rows}</dl>'
        lines = "".join(f'<li style="--in: {depth}" class="{"dir" if folder else "text" if name.endswith(".srt") else "file"}">{html.escape(name)}</li>' for depth, name, folder in TREES[shown])
        return f'\n          <ul class="tree">{lines}</ul>'
    name, alt = shown
    file = f"assets/{name[1:]}.jpg" if name.startswith("@") else f"assets/guides/{name}.jpg"
    if not (SITE / file).exists():
        sys.exit(f"no {file} in site")
    return f'\n          <img src="../../{file}" width="1200" height="772" loading="lazy" alt="{html.escape(alt)}">' if not name.startswith("@") else \
        f'\n          <img src="../../{file}" loading="lazy" alt="{html.escape(alt)}">'


def head(title, about, path, up):
    return f"""<!doctype html>
<!-- Made by scripts/make-guides.py: change that, not this page. -->
<html lang="en">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <link rel="canonical" href="https://tunnellabs.online/{path}">
  <script>if (location.hostname.endsWith(".github.io")) location.replace("https://tunnellabs.online/{path}" + location.search + location.hash);</script>
  <title>{title}</title>
  <meta name="description" content="{html.escape(about)}">
  <meta name="theme-color" content="#0b090b">
  <link rel="icon" href="{up}assets/icon.png">
  <meta property="og:title" content="{title}">
  <meta property="og:description" content="{html.escape(about)}">
  <meta property="og:image" content="https://tunnellabs.online/assets/share.jpg">
  <meta property="og:url" content="https://tunnellabs.online/{path}">
  <meta name="twitter:card" content="summary_large_image">
  <link rel="preload" href="{up}assets/fonts/bricolage-grotesque.woff2" as="font" type="font/woff2" crossorigin>
  <link rel="stylesheet" href="{up}assets/{re.search(r'style[.]css[?]v=[0-9]+', install).group(0)}">
  <script>document.documentElement.classList.add("js"); setTimeout(() => {{ if (!window.tunnelReady) document.documentElement.classList.remove("js"); }}, 2500);</script>
  <script src="{up}assets/{re.search(r'main[.]js[?]v=[0-9]+', install).group(0)}" defer></script>
</head>
<body>
  {part('<svg width="0"', '</svg>' + chr(10) + chr(10), up)}  {part('<header class="top">', '</header>', up)}
"""


def foot(up):
    return f"""
  {part('<footer>', '</footer>', up).replace('    </div>' + chr(10) + '  </footer>', MARKS + '    </div>' + chr(10) + '  </footer>')}
</body>
</html>
"""


def details(pairs):
    return "".join(f"\n        <details><summary>{words(q)}</summary><p>{words(a)}</p></details>" for q, a in pairs)


def tile(g, at):
    icon = f'<img src="{at}assets/marks/{g["icon"]}" width="44" height="44" alt="">' if g["icon"] else '<svg class="own" aria-hidden="true" viewBox="0 0 44 44"><rect x="4.500" y="4.500" width="35" height="35" rx="8.500" fill="#3a2d22"/><g stroke="#ffb54a" stroke-width="2.600" stroke-linecap="round"><path d="M12.500 16h19"/><path d="M12.500 22.500h13" opacity=".7"/><path d="M12.500 29h16" opacity=".45"/></g></svg>'.replace("00\"", "\"")
    return icon


def guide(g):
    up = "../../"
    film, alt = g["film"]
    for kind in (".mp4", ".jpg", "-still.jpg"):
        if not (SITE / "assets" / "guides" / (film + kind)).exists():
            sys.exit(f"no {film}{kind} in site/assets/guides")
    facts = "".join(f"<div><dt>{q}</dt><dd>{words(a)}</dd></div>" for q, a in g["facts"])
    steps = "".join(f"""
      <li class="reveal{'' if shown is None else ' shows'}">
        <span class="arch" aria-hidden="true">{i}</span>
        <div>
          <h3>{words(title)}</h3>
          <p>{words(text)}</p>{picture(shown) if not isinstance(shown, tuple) else ''}
        </div>{picture(shown) if isinstance(shown, tuple) else ''}
      </li>""" for i, (title, text, shown) in enumerate(g["steps"], 1))
    know = "".join(f"\n        <li><h3>{words(t)}</h3><p>{words(x)}</p></li>" for t, x in g["know"])
    tried = f'\n    <p class="note tried reveal">{words(g["tried"])} <a href="{ISSUES}">Tell us how it went.</a></p>' if g.get("tried") else ""
    others = "".join(f'\n        <a href="../{o["slug"]}/"{" aria-current=page" if o is g else ""}>{tile(o, up)}<span>{o["name"]}</span></a>' for o in GUIDES)
    icon = f'<img class="mark reveal" src="{up}assets/marks/{g["icon"]}" width="84" height="84" alt="">\n      ' if g["icon"] else ""
    return head(f"{g['title'].rstrip('.')} · Tunnel guides", re.sub("<.+?>", "", g["lede"]), f"guides/{g['slug']}/", up) + f"""
  <main class="guide how wrap">
    <div class="head">
      {icon}<p class="eyebrow reveal"><a href="../">Guides</a> <i aria-hidden="true">›</i> {g['group']}</p>
      <h1 class="display reveal d1">{g['title']}</h1>
      <p class="lede reveal d2">{words(g['lede'])}</p>
    </div>
    <dl class="facts reveal">{facts}</dl>
    <figure class="reveal"><div class="stage" style="--shape: {g.get('shape', '1600 / 1030')}"><div class="shot" data-film="{up}assets/guides/{film}.mp4"><picture><source media="(prefers-reduced-motion: reduce)" srcset="{up}assets/guides/{film}-still.jpg"><img src="{up}assets/guides/{film}.jpg" width="1600" height="{g.get('shape', '1600 / 1030')[7:]}" alt="{html.escape(alt)}"></picture></div></div></figure>

    <ol class="guide-steps">{steps}
    </ol>{tried}

    <section class="know">
      <h2 class="reveal">Good to know</h2>
      <ul class="reveal">{know}
      </ul>
    </section>

    <section class="asks">
      <h2 class="reveal">If something isn’t right</h2>
      <div class="reveal">{details(g['asks'])}
      </div>
    </section>

    <nav class="others" aria-label="Other guides">
      <h2 class="reveal">The other guides</h2>
      <div class="reveal">{others}
      </div>
    </nav>
  </main>
""" + foot(up)


# ---------- The page that lists them ----------

LINES = {
    "folder": "Movies, Downloads, wherever they are.", "external-drive": "Plug in, watch, unplug. Films wait for it.",
    "google-drive": "Starts in moments, comes in as you watch.", "dropbox": "Starts in moments, comes in as you watch.", "onedrive": "Brings the whole film first, then plays.",
    "icloud-drive": "Part of your Mac already.", "box": "Through Box’s own Mac app.", "proton-drive": "Through Proton’s own Mac app.",
    "nas": "A box of drives at home, or another computer.", "server": "By its address, a name and a password.", "web-link": "Paste a link to a film’s file, and watch.",
    "names": "How to name films, shows and subtitles.", "versions": "A film twice, its trailers, and the films that follow it.", "tv": "With AirPlay, from your Mac to the big screen.",
}
CHOOSE = [("They’re on this Mac, or on a drive I plug in.", "folder", "Start with a folder."), ("They’re in the cloud.", "google-drive", "Each service has its own guide. Google Drive and Dropbox start quickest."),
          ("They’re on a box at home that others watch from too.", "nas", "That’s a NAS."), ("Somebody gave me an address, a name and a password.", "server", "That’s a server."),
          ("Somebody sent me a link.", "web-link", "Paste it into Tunnel.")]
WORDS = [("NAS", "Network-attached storage: a small box with drives in it, plugged into your router. Everyone at home can reach the files on it."),
         ("Shared folder", "A folder on one computer that others on the same network may open. The usual way to do it is called SMB. Every Mac, Windows PC and NAS speaks it."),
         ("Server", "A computer that hands out files or pages when asked. It can stand in your home or on the other side of the world."),
         ("SFTP and FTP", "Two ways to reach files on a server. SFTP protects everything on the way. FTP is older, and can be open for others to read."),
         ("Address", "Where to find a computer on a network. A name, like nas.local, or a number, like 192.168.1.20."),
         ("Stream", "To play a film while it comes in, instead of downloading all of it first."),
         ("Keychain", "Where your Mac keeps passwords, locked. Tunnel puts a server’s password there if you ask it to.")]
ASKED = [("Does Tunnel copy or upload my films?", "No. They stay where they are, and Tunnel only reads them. A film leaves your Mac only when you <a href=\"../../guides/tv/\">send it to your own TV</a>, and then it goes straight there."),
         ("Do I need an account?", "Not for Tunnel. A cloud service needs its own, which you have already if your films are there."),
         ("Can I mix places?", "Yes, all of them. Films from a drive, Google Drive and a NAS stand on one shelf, and a small mark on the poster says where each one lives."),
         ("Which place plays best?", "A film on your Mac or on a drive starts at once and needs no connection. From far away, the film’s size and your connection decide. Tunnel always plays it at its own quality."),
         ("What happens to my films when a place is away?", "They stay in your library, in grey, with your place in each. Bring it back, and they play."),
         ("How do I take a place out again?", "Control-click it in Tunnel’s sidebar and choose [[Remove from Library]]. Only Tunnel forgets it. The films stay where they are."), TROUBLE]


def index():
    up = "../"
    by = {g["slug"]: g for g in GUIDES}
    groups = ""
    for group in dict.fromkeys(g["group"] for g in GUIDES):
        links = "".join(f'\n          <a href="{g["slug"]}/">{tile(g, up)}<span><b>{g["name"]}</b>{LINES[g["slug"]]}</span></a>' for g in GUIDES if g["group"] == group)
        here = ' id="cloud"' if "cloud" in group else ""
        groups += f'\n      <section class="reveal"{here}><h2>{group}</h2>\n        <div class="tiles">{links}\n        </div>\n      </section>'
    choose = "".join(f'\n        <a href="{"#cloud" if slug == "google-drive" else slug + "/"}"><q>{said}</q><span>{then}</span>{tile(by[slug], up)}</a>' for said, slug, then in CHOOSE)
    glossary = "".join(f"<div><dt>{w}</dt><dd>{m}</dd></div>" for w, m in WORDS)
    return head("Guides: every place your films can live · Tunnel", "Short guides with pictures: films on your Mac, an external drive, Google Drive, OneDrive, Dropbox, iCloud, a NAS, a server or a web link.", "guides/", up) + f"""
  <main class="guide how all-guides wrap">
    <div class="head">
      <p class="eyebrow reveal">Guides</p>
      <h1 class="display reveal d1">Bring your films in.</h1>
      <p class="lede reveal d2">A short guide for every place films can live, with pictures of each step. No need to know the words first.</p>
    </div>

    <div class="groups">{groups}
    </div>

    <section class="choose">
      <h2 class="reveal">Not sure which one is yours?</h2>
      <div class="reveal">{choose}
      </div>
    </section>

    <section class="asks">
      <h2 class="reveal">Questions people ask</h2>
      <div class="reveal">{details([(q, a.replace('../../', '../')) for q, a in ASKED])}
      </div>
    </section>

    <section class="glossary">
      <h2 class="reveal">Words you may meet</h2>
      <dl class="reveal">{glossary}</dl>
    </section>

    <p class="before reveal">Haven’t got Tunnel yet? <a href="../install/">The install guide</a> takes about a minute.</p>
  </main>
""" + foot(up)


pages = {"guides/index.html": index()} | {f"guides/{g['slug']}/index.html": guide(g) for g in GUIDES}
if "--check" in sys.argv:
    stale = [name for name, page in pages.items() if not (SITE / name).exists() or (SITE / name).read_text() != page]
    if stale:
        sys.exit(f"{', '.join(stale)}: not what scripts/make-guides.py makes: run it")
    print("The guides are up to date")
else:
    for name, page in pages.items():
        (SITE / name).parent.mkdir(parents=True, exist_ok=True)
        (SITE / name).write_text(page)
    print(f"wrote {len(pages)} pages in site/guides")
