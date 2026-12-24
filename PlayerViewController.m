#import "PlayerViewController.h"
#import <MediaPlayer/MediaPlayer.h>

// Geometry inside the theme images (1200 x 1800 px, both themes share the same layout)
static const CGFloat kImgW   = 1200.0;
static const CGFloat kImgH   = 1800.0;
static const CGFloat kWheelX = 615.0;
static const CGFloat kWheelY = 1318.0;
static const CGFloat kOuterR = 435.0;
static const CGFloat kInnerR = 168.0;

// Album cover area and the text strip under it (image px)
static const CGFloat kCoverX0 = 185.0, kCoverY0 = 62.0,  kCoverX1 = 1047.0, kCoverY1 = 816.0;
static const CGFloat kTextX0  = 219.0, kTextY0  = 812.0, kTextX1  = 1031.0, kTextY1  = 882.0;

static NSString *const kThemeKey = @"ClickPodTheme";   // 0 = blue, 1 = black
static NSString *const kAllSongsName = @"All Songs";   // the default playlist
static NSString *const kUserPlaylistsKey = @"ClickPodUserPlaylists";   // playlists made on the phone
static const CGFloat kBarH = 38.0;                     // height of the pinned "Leave playlist" bar (same as a list row)

typedef NS_ENUM(NSInteger, WheelZone) {
    WheelZoneNone = 0,
    WheelZoneCenter,
    WheelZoneMenu,
    WheelZonePlay,
    WheelZonePrev,
    WheelZoneNext
};

@interface PlayerViewController ()
@property (nonatomic, strong) UIImageView *background;
@property (nonatomic, strong) UIImageView *coverView;
@property (nonatomic, strong) UILabel *coverPlaceholder;
@property (nonatomic, strong) UILabel *titleLabel;
@property (nonatomic, strong) UILabel *albumLabel;
@property (nonatomic, strong) UILabel *elapsedLabel;
@property (nonatomic, strong) UILabel *remainingLabel;
@property (nonatomic, strong) UILabel *hudLabel;
@property (nonatomic, strong) UIProgressView *progress;
@property (nonatomic, strong) UITableView *table;
@property (nonatomic, assign) CGRect coverRect;

@property (nonatomic, assign) NSInteger theme;
@property (nonatomic, strong) NSMutableArray *playlists;   // each: @{@"name": NSString, @"songs": NSArray of paths}. [0] = All Songs
@property (nonatomic, assign) NSInteger openPlaylist;      // -1 = playlist list is showing, otherwise index into playlists
@property (nonatomic, strong) NSArray *queue;              // paths being played (the playlist the song was started from)
@property (nonatomic, copy) NSString *queueName;           // name of that playlist, so new songs join the queue
@property (nonatomic, copy) NSString *currentPath;         // the song that is playing
@property (nonatomic, strong) AVAudioPlayer *player;
// Top level: row 0 = theme, rows 1... = playlists.  Inside a playlist: rows 0... = songs, -1 = the pinned Leave bar.
@property (nonatomic, assign) NSInteger selectedRow;
@property (nonatomic, strong) UIView *leaveBar;
@property (nonatomic, strong) UILabel *leaveName;
@property (nonatomic, strong) UIButton *leaveBtn;
@property (nonatomic, strong) NSMutableArray *userPlaylists;   // playlists made on the phone: @{@"name", @"songs"} (saved in NSUserDefaults)
@property (nonatomic, copy) NSString *pickerSong;              // non-nil while the "add to playlist" picker is showing
@property (nonatomic, strong) NSArray *pickerRows;
@property (nonatomic, assign) NSInteger pickerReturnRow;
@property (nonatomic, copy) NSString *pendingSong;             // song waiting for the name of a new playlist
@property (nonatomic, assign) NSInteger pendingDelete;         // index into userPlaylists waiting for delete confirmation
@property (nonatomic, assign) BOOL held;                       // the center button was held (options opened), so do not also "click"
@property (nonatomic, assign) float volume;
@property (nonatomic, strong) NSTimer *uiTimer;

// touch tracking
@property (nonatomic, weak) UITouch *activeTouch;
@property (nonatomic, assign) WheelZone downZone;
@property (nonatomic, assign) CGFloat lastAngle;
@property (nonatomic, assign) CGFloat totalRotation;
@property (nonatomic, assign) BOOL rotating;
@property (nonatomic, assign) CGFloat rotationAccumulator;
@property (nonatomic, strong) NSTimer *holdTimer;
@property (nonatomic, strong) NSTimer *seekTimer;
@property (nonatomic, assign) BOOL seeking;
@end

@implementation PlayerViewController

#pragma mark - Lifecycle

- (BOOL)prefersStatusBarHidden { return YES; }
- (UIInterfaceOrientationMask)supportedInterfaceOrientations { return UIInterfaceOrientationMaskPortrait; }
- (BOOL)shouldAutorotate { return NO; }
- (BOOL)canBecomeFirstResponder { return YES; }

- (void)viewDidLoad {
    [super viewDidLoad];

    CGRect b = [UIScreen mainScreen].bounds;
    self.view.backgroundColor = [UIColor blackColor];

    self.theme = [[NSUserDefaults standardUserDefaults] integerForKey:kThemeKey];

    self.background = [[UIImageView alloc] initWithFrame:b];
    self.background.contentMode = UIViewContentModeScaleAspectFill;
    self.background.clipsToBounds = YES;
    [self.view addSubview:self.background];
    [self applyTheme];

    // --- layout from the design mock-up: cover on top, text strip under it ---
    CGRect cover = [self rectFromImageX0:kCoverX0 y0:kCoverY0 x1:kCoverX1 y1:kCoverY1];
    CGRect text  = [self rectFromImageX0:kTextX0  y0:kTextY0  x1:kTextX1  y1:kTextY1];
    self.coverRect = cover;

    self.coverView = [[UIImageView alloc] initWithFrame:cover];
    self.coverView.contentMode = UIViewContentModeScaleAspectFit;
    self.coverView.clipsToBounds = YES;
    [self.view addSubview:self.coverView];

    self.coverPlaceholder = [[UILabel alloc] initWithFrame:cover];
    self.coverPlaceholder.backgroundColor = [UIColor clearColor];
    self.coverPlaceholder.textColor = [UIColor colorWithWhite:1 alpha:0.22];
    self.coverPlaceholder.textAlignment = NSTextAlignmentCenter;
    self.coverPlaceholder.font = [UIFont systemFontOfSize:cover.size.height * 0.45];
    self.coverPlaceholder.text = @"\u266B";
    [self.view addSubview:self.coverPlaceholder];

    CGFloat lineH = text.size.height / 2.0;
    self.titleLabel = [self makeLabelWithFrame:CGRectMake(text.origin.x, text.origin.y, text.size.width, lineH)
                                          size:lineH * 0.78 bold:YES];
    self.albumLabel = [self makeLabelWithFrame:CGRectMake(text.origin.x, text.origin.y + lineH, text.size.width, lineH)
                                          size:lineH * 0.68 bold:NO];
    self.albumLabel.textColor = [UIColor colorWithWhite:1 alpha:0.7];

    self.progress = [[UIProgressView alloc] initWithProgressViewStyle:UIProgressViewStyleDefault];
    self.progress.frame = CGRectMake(cover.origin.x, CGRectGetMaxY(cover) - 4, cover.size.width, 3);
    self.progress.trackTintColor = [UIColor colorWithWhite:1 alpha:0.25];
    self.progress.progressTintColor = [UIColor whiteColor];
    [self.view addSubview:self.progress];

    self.elapsedLabel = [self makeLabelWithFrame:CGRectMake(cover.origin.x + 2, CGRectGetMaxY(cover) - 22, 60, 16) size:11 bold:NO];
    self.elapsedLabel.textAlignment = NSTextAlignmentLeft;
    self.remainingLabel = [self makeLabelWithFrame:CGRectMake(CGRectGetMaxX(cover) - 62, CGRectGetMaxY(cover) - 22, 60, 16) size:11 bold:NO];
    self.remainingLabel.textAlignment = NSTextAlignmentRight;
    self.elapsedLabel.text = @"0:00";
    self.remainingLabel.text = @"-0:00";

    self.hudLabel = [self makeLabelWithFrame:CGRectMake(CGRectGetMidX(cover) - 60, CGRectGetMidY(cover) - 17, 120, 34) size:18 bold:YES];
    self.hudLabel.backgroundColor = [UIColor colorWithWhite:0 alpha:0.6];
    self.hudLabel.layer.cornerRadius = 8;
    self.hudLabel.clipsToBounds = YES;
    self.hudLabel.alpha = 0;

    self.table = [[UITableView alloc] initWithFrame:cover style:UITableViewStylePlain];
    self.table.dataSource = self;
    self.table.delegate = self;
    self.table.backgroundColor = [UIColor colorWithWhite:0.04 alpha:0.92];
    self.table.separatorColor = [UIColor colorWithWhite:1 alpha:0.15];
    self.table.rowHeight = 38;
    [self.view addSubview:self.table];
    UILongPressGestureRecognizer *lp = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(tableLongPress:)];
    lp.minimumPressDuration = 0.6;
    [self.table addGestureRecognizer:lp];

    // pinned "Leave playlist" bar: sits above the list and does not scroll with it
    self.leaveBar = [[UIView alloc] initWithFrame:CGRectMake(cover.origin.x, cover.origin.y, cover.size.width, kBarH)];
    self.leaveBar.backgroundColor = [UIColor colorWithWhite:0.12 alpha:0.97];
    self.leaveBar.hidden = YES;
    UIButton *leaveBtn = [UIButton buttonWithType:UIButtonTypeCustom];
    leaveBtn.frame = self.leaveBar.bounds;
    leaveBtn.contentHorizontalAlignment = UIControlContentHorizontalAlignmentLeft;
    leaveBtn.contentEdgeInsets = UIEdgeInsetsMake(0, 14, 0, 0);
    leaveBtn.titleLabel.font = [UIFont boldSystemFontOfSize:15];
    [leaveBtn setTitle:@"\u2039  Leave playlist" forState:UIControlStateNormal];
    [leaveBtn setTitleColor:[UIColor whiteColor] forState:UIControlStateNormal];
    [leaveBtn addTarget:self action:@selector(barTapped) forControlEvents:UIControlEventTouchUpInside];
    self.leaveBtn = leaveBtn;
    [self.leaveBar addSubview:leaveBtn];
    self.leaveName = [[UILabel alloc] initWithFrame:CGRectMake(cover.size.width * 0.5, 0, cover.size.width * 0.5 - 14, kBarH)];
    self.leaveName.backgroundColor = [UIColor clearColor];
    self.leaveName.textColor = [UIColor colorWithWhite:1 alpha:0.55];
    self.leaveName.font = [UIFont systemFontOfSize:13];
    self.leaveName.textAlignment = NSTextAlignmentRight;
    self.leaveName.userInteractionEnabled = NO;
    [self.leaveBar addSubview:self.leaveName];
    UIView *barLine = [[UIView alloc] initWithFrame:CGRectMake(0, kBarH - 1, cover.size.width, 1)];
    barLine.backgroundColor = [UIColor colorWithWhite:1 alpha:0.2];
    barLine.userInteractionEnabled = NO;
    [self.leaveBar addSubview:barLine];
    [self.view addSubview:self.leaveBar];
    [self.view bringSubviewToFront:self.hudLabel];   // messages such as "Added to ..." show over the list

    self.volume = 0.8f;
    self.openPlaylist = -1;
    [self loadUserPlaylists];
    self.playlists = [NSMutableArray array];
    self.queueName = kAllSongsName;
    [self rescanLibrary];
    self.queue = [self songsForPlaylistNamed:kAllSongsName];

    AVAudioSession *session = [AVAudioSession sharedInstance];
    [session setCategory:AVAudioSessionCategoryPlayback error:nil];
    [session setActive:YES error:nil];
    [[UIApplication sharedApplication] beginReceivingRemoteControlEvents];
    [self becomeFirstResponder];

    if (self.queue.count == 0) {
        self.titleLabel.text = @"No songs found";
        self.albumLabel.text = @"Put .mp3 files in /var/mobile/Music";
    } else {
        self.titleLabel.text = @"ClickPod";
        self.albumLabel.text = [NSString stringWithFormat:@"%lu songs", (unsigned long)self.queue.count];
    }
    [self.table reloadData];
    [self selectRow:1];   // start on the All Songs playlist (the Theme row is just above it)

    self.uiTimer = [NSTimer scheduledTimerWithTimeInterval:0.25 target:self selector:@selector(tick) userInfo:nil repeats:YES];
}

- (UILabel *)makeLabelWithFrame:(CGRect)f size:(CGFloat)size bold:(BOOL)bold {
    UILabel *l = [[UILabel alloc] initWithFrame:f];
    l.backgroundColor = [UIColor clearColor];
    l.textColor = [UIColor whiteColor];
    l.shadowColor = [UIColor colorWithWhite:0 alpha:0.5];
    l.shadowOffset = CGSizeMake(0, 1);
    l.font = bold ? [UIFont boldSystemFontOfSize:size] : [UIFont systemFontOfSize:size];
    l.textAlignment = NSTextAlignmentCenter;
    l.adjustsFontSizeToFitWidth = YES;
    l.minimumScaleFactor = 0.6;
    [self.view addSubview:l];
    return l;
}

#pragma mark - Theme

- (void)applyTheme {
    NSString *name = (self.theme == 1) ? @"wheel_black" : @"wheel";
    NSString *path = [[NSBundle mainBundle] pathForResource:name ofType:@"jpg"];
    self.background.image = [UIImage imageWithContentsOfFile:path];
}

- (void)toggleTheme {
    self.theme = (self.theme == 1) ? 0 : 1;
    [[NSUserDefaults standardUserDefaults] setInteger:self.theme forKey:kThemeKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
    [self applyTheme];
    NSIndexPath *ip = [NSIndexPath indexPathForRow:0 inSection:0];
    [self.table reloadRowsAtIndexPaths:@[ip] withRowAnimation:UITableViewRowAnimationNone];
    [self selectRow:0];
}

#pragma mark - Geometry

- (CGFloat)imageScale {
    CGSize s = self.view.bounds.size;
    return MAX(s.width / kImgW, s.height / kImgH);
}

- (CGPoint)imagePointToView:(CGPoint)p {
    CGSize s = self.view.bounds.size;
    CGFloat k = [self imageScale];
    CGFloat ox = (s.width - kImgW * k) / 2.0;
    CGFloat oy = (s.height - kImgH * k) / 2.0;
    return CGPointMake(ox + p.x * k, oy + p.y * k);
}

- (CGRect)rectFromImageX0:(CGFloat)x0 y0:(CGFloat)y0 x1:(CGFloat)x1 y1:(CGFloat)y1 {
    CGPoint a = [self imagePointToView:CGPointMake(x0, y0)];
    CGPoint c = [self imagePointToView:CGPointMake(x1, y1)];
    return CGRectMake(a.x, a.y, c.x - a.x, c.y - a.y);
}

- (CGPoint)wheelCenter { return [self imagePointToView:CGPointMake(kWheelX, kWheelY)]; }
- (CGFloat)wheelRadius { return kOuterR * [self imageScale]; }
- (CGFloat)centerRadius { return kInnerR * [self imageScale]; }

#pragma mark - Library

// Rebuilds every playlist from the music folders. "All Songs" holds every song found, so new files show up in it by themselves.
// Any sub-folder of /var/mobile/Music also becomes a playlist of its own.
- (void)rescanLibrary {
    NSString *musicRoot = @"/var/mobile/Music";
    NSArray *dirs = @[ musicRoot,
                       @"/var/mobile/Media/Music",
                       @"/var/mobile/Media/Downloads",
                       [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject] ];
    NSSet *exts = [NSSet setWithObjects:@"mp3", @"m4a", @"aac", @"wav", @"aif", @"aiff", nil];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSMutableSet *seen = [NSMutableSet set];
    NSMutableArray *all = [NSMutableArray array];
    NSMutableDictionary *folders = [NSMutableDictionary dictionary];   // folder name -> NSMutableArray of paths
    for (NSString *dir in dirs) {
        if (!dir) continue;
        NSDirectoryEnumerator *en = [fm enumeratorAtPath:dir];
        NSString *rel;
        while ((rel = [en nextObject])) {
            if (![exts containsObject:[[rel pathExtension] lowercaseString]]) continue;
            NSString *full = [dir stringByAppendingPathComponent:rel];
            if ([seen containsObject:full]) continue;
            [seen addObject:full];
            [all addObject:full];
            if ([dir isEqualToString:musicRoot]) {
                NSArray *parts = [rel pathComponents];
                if (parts.count > 1) {
                    NSString *folder = parts[0];
                    NSMutableArray *list = folders[folder];
                    if (!list) { list = [NSMutableArray array]; folders[folder] = list; }
                    [list addObject:full];
                }
            }
        }
    }
    NSComparator byName = ^NSComparisonResult(NSString *a, NSString *b) {
        return [[a lastPathComponent] caseInsensitiveCompare:[b lastPathComponent]];
    };
    [all sortUsingComparator:byName];

    [self.playlists removeAllObjects];
    [self.playlists addObject:@{ @"name": kAllSongsName, @"songs": all }];
    NSArray *names = [[folders allKeys] sortedArrayUsingSelector:@selector(caseInsensitiveCompare:)];
    for (NSString *name in names) {
        NSMutableArray *list = folders[name];
        [list sortUsingComparator:byName];
        [self.playlists addObject:@{ @"name": name, @"songs": list }];
    }
    // playlists made on the phone (songs whose files are gone are left out of the list but stay saved)
    for (NSUInteger i = 0; i < self.userPlaylists.count; i++) {
        NSDictionary *u = self.userPlaylists[i];
        NSMutableArray *present = [NSMutableArray array];
        for (NSString *path in u[@"songs"])
            if ([fm fileExistsAtPath:path]) [present addObject:path];
        [self.playlists addObject:@{ @"name": u[@"name"], @"songs": present, @"user": @(i) }];
    }
}

// Re-reads the folders (picks up new songs) and keeps the open playlist and the play queue pointing at the right lists.
- (void)refreshLibrary {
    NSString *openName = nil;
    if (self.openPlaylist >= 0 && self.openPlaylist < (NSInteger)self.playlists.count)
        openName = self.playlists[self.openPlaylist][@"name"];
    [self rescanLibrary];
    self.openPlaylist = -1;
    if (openName) {
        for (NSUInteger i = 0; i < self.playlists.count; i++)
            if ([self.playlists[i][@"name"] isEqualToString:openName]) { self.openPlaylist = (NSInteger)i; break; }
    }
    NSArray *q = [self songsForPlaylistNamed:self.queueName];
    if (q) self.queue = q;
}

- (NSArray *)songsForPlaylistNamed:(NSString *)name {
    for (NSDictionary *pl in self.playlists)
        if ([pl[@"name"] isEqualToString:name]) return pl[@"songs"];
    return nil;
}

- (BOOL)inPlaylist { return self.openPlaylist >= 0 && self.openPlaylist < (NSInteger)self.playlists.count; }

- (NSArray *)openSongs { return [self inPlaylist] ? self.playlists[self.openPlaylist][@"songs"] : @[]; }

- (NSString *)displayNameForPath:(NSString *)path {
    return [[path lastPathComponent] stringByDeletingPathExtension];
}

#pragma mark - Saved playlists

- (void)loadUserPlaylists {
    self.userPlaylists = [NSMutableArray array];
    NSArray *saved = [[NSUserDefaults standardUserDefaults] arrayForKey:kUserPlaylistsKey];
    for (id d in saved) {
        if (![d isKindOfClass:[NSDictionary class]]) continue;
        NSString *name = d[@"name"];
        NSArray *songs = d[@"songs"];
        if (![name isKindOfClass:[NSString class]]) continue;
        NSMutableArray *list = [NSMutableArray arrayWithArray:([songs isKindOfClass:[NSArray class]] ? songs : @[])];
        [self.userPlaylists addObject:[@{ @"name": name, @"songs": list } mutableCopy]];
    }
}

- (void)saveUserPlaylists {
    [[NSUserDefaults standardUserDefaults] setObject:self.userPlaylists forKey:kUserPlaylistsKey];
    [[NSUserDefaults standardUserDefaults] synchronize];
}

- (NSString *)uniquePlaylistName:(NSString *)base {
    NSString *name = base;
    int n = 2;
    for (;;) {
        BOOL taken = NO;
        for (NSDictionary *pl in self.playlists)
            if ([pl[@"name"] caseInsensitiveCompare:name] == NSOrderedSame) { taken = YES; break; }
        if (!taken) return name;
        name = [NSString stringWithFormat:@"%@ %d", base, n++];
    }
}

- (void)createPlaylistNamed:(NSString *)typed withSong:(NSString *)song {
    NSString *base = [typed stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (base.length == 0) base = [NSString stringWithFormat:@"Playlist %lu", (unsigned long)self.userPlaylists.count + 1];
    NSString *name = [self uniquePlaylistName:base];
    NSMutableArray *songs = [NSMutableArray array];
    if (song) [songs addObject:song];
    [self.userPlaylists addObject:[@{ @"name": name, @"songs": songs } mutableCopy]];
    [self saveUserPlaylists];

    if ([self inPicker]) {                       // came from "Add to playlist > New playlist"
        [self closePicker];
        [self showHUD:[NSString stringWithFormat:@"Added to %@", name]];
        return;
    }
    [self refreshLibrary];
    [self layoutList];
    [self.table reloadData];
    NSInteger row = 1;
    for (NSUInteger k = 0; k < self.playlists.count; k++)
        if ([self.playlists[k][@"name"] isEqualToString:name]) { row = (NSInteger)k + 1; break; }
    [self selectRow:row];
}

- (void)askNewPlaylistName {
    UIAlertView *av = [[UIAlertView alloc] initWithTitle:@"New playlist" message:nil delegate:self
                                       cancelButtonTitle:@"Cancel" otherButtonTitles:@"Create", nil];
    av.tag = 1;
    av.alertViewStyle = UIAlertViewStylePlainTextInput;
    UITextField *tf = [av textFieldAtIndex:0];
    tf.text = [NSString stringWithFormat:@"Playlist %lu", (unsigned long)self.userPlaylists.count + 1];
    tf.autocapitalizationType = UITextAutocapitalizationTypeWords;
    [av show];
}

- (void)confirmDeleteUserPlaylist:(NSInteger)u name:(NSString *)name {
    self.pendingDelete = u;
    UIAlertView *av = [[UIAlertView alloc] initWithTitle:@"Delete playlist?"
                                                 message:[NSString stringWithFormat:@"\"%@\" will be deleted. The songs stay on your phone.", name]
                                                delegate:self cancelButtonTitle:@"Cancel" otherButtonTitles:@"Delete", nil];
    av.tag = 2;
    [av show];
}

- (void)alertView:(UIAlertView *)av clickedButtonAtIndex:(NSInteger)i {
    BOOL cancelled = (i == av.cancelButtonIndex);
    if (av.tag == 1) {                                   // new playlist name
        NSString *song = self.pendingSong;
        self.pendingSong = nil;
        if (cancelled) return;
        [self createPlaylistNamed:[av textFieldAtIndex:0].text withSong:song];
    } else if (av.tag == 2) {                            // delete confirmation
        if (cancelled) return;
        NSInteger u = self.pendingDelete;
        if (u < 0 || u >= (NSInteger)self.userPlaylists.count) return;
        NSString *name = self.userPlaylists[u][@"name"];
        [self.userPlaylists removeObjectAtIndex:u];
        [self saveUserPlaylists];
        if ([self.queueName isEqualToString:name]) self.queueName = kAllSongsName;
        NSInteger row = self.selectedRow;
        [self refreshLibrary];
        [self layoutList];
        [self.table reloadData];
        [self selectRow:row];
        [self showHUD:@"Playlist deleted"];
    }
}

#pragma mark - Table (top level: theme, playlists, "+ New playlist". Inside a playlist: its songs under the pinned Leave bar. Picker: where to add a song, under the pinned Cancel bar)

- (BOOL)inPicker { return self.pickerSong != nil; }
- (BOOL)hasBar { return [self inPicker] || [self inPlaylist]; }

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)sec {
    if ([self inPicker]) return (NSInteger)self.pickerRows.count;
    if ([self inPlaylist]) return (NSInteger)[self openSongs].count;
    return (NSInteger)self.playlists.count + 2;            // theme + playlists + "New playlist"
}

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [tv dequeueReusableCellWithIdentifier:@"c"];
    if (!c) {
        c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"c"];
        c.backgroundColor = [UIColor clearColor];
        UIView *sel = [[UIView alloc] init];
        sel.backgroundColor = [UIColor colorWithRed:0.25 green:0.4 blue:0.85 alpha:1];
        c.selectedBackgroundView = sel;
    }
    c.textLabel.textColor = [UIColor whiteColor];
    c.textLabel.font = [UIFont systemFontOfSize:15];

    if ([self inPicker]) {
        NSDictionary *r = self.pickerRows[ip.row];
        c.textLabel.text = r[@"title"];
        if ([r[@"type"] isEqualToString:@"remove"]) c.textLabel.textColor = [UIColor colorWithRed:1.0 green:0.5 blue:0.45 alpha:1];
        if ([r[@"type"] isEqualToString:@"new"]) c.textLabel.font = [UIFont boldSystemFontOfSize:15];
    } else if ([self inPlaylist]) {
        NSString *path = [self openSongs][ip.row];
        NSString *name = [self displayNameForPath:path];
        BOOL playing = [path isEqualToString:self.currentPath];
        c.textLabel.text = playing ? [@"\u266B " stringByAppendingString:name] : name;
    } else if (ip.row == 0) {
        c.textLabel.text = [NSString stringWithFormat:@"Theme: %@  \u203A", self.theme == 1 ? @"Black" : @"Blue"];
        c.textLabel.font = [UIFont boldSystemFontOfSize:15];
    } else if (ip.row == (NSInteger)self.playlists.count + 1) {
        c.textLabel.text = @"+  New playlist";
        c.textLabel.font = [UIFont boldSystemFontOfSize:15];
    } else {
        NSDictionary *pl = self.playlists[ip.row - 1];
        c.textLabel.text = [NSString stringWithFormat:@"%@  (%lu)  \u203A", pl[@"name"], (unsigned long)[pl[@"songs"] count]];
    }
    return c;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    self.selectedRow = ip.row;
    [self activateSelectedRow];
}

- (void)activateSelectedRow {
    if (self.selectedRow < 0) { [self barTapped]; return; }       // the pinned Leave / Cancel bar
    if ([self inPicker]) { [self activatePickerRow]; return; }
    if (![self inPlaylist]) {
        if (self.selectedRow == 0) [self toggleTheme];
        else if (self.selectedRow == (NSInteger)self.playlists.count + 1) { self.pendingSong = nil; [self askNewPlaylistName]; }
        else [self enterPlaylist:self.selectedRow - 1];
        return;
    }
    NSArray *songs = [self openSongs];
    if (self.selectedRow >= (NSInteger)songs.count) return;
    self.queue = songs;
    self.queueName = self.playlists[self.openPlaylist][@"name"];
    [self playPath:songs[self.selectedRow]];
    [self setListVisible:NO];
}

- (void)selectRow:(NSInteger)row {
    BOOL bar = [self hasBar];
    NSInteger count = [self tableView:self.table numberOfRowsInSection:0];
    NSInteger minRow = bar ? -1 : 0;           // with a pinned bar, row -1 is that bar
    row = MAX(minRow, MIN(row, count - 1));
    self.selectedRow = row;
    if (row < 0) {
        NSIndexPath *old = [self.table indexPathForSelectedRow];
        if (old) [self.table deselectRowAtIndexPath:old animated:NO];
        [self highlightLeaveBar:YES];
        return;
    }
    [self highlightLeaveBar:NO];
    NSIndexPath *ip = [NSIndexPath indexPathForRow:row inSection:0];
    [self.table selectRowAtIndexPath:ip animated:NO scrollPosition:UITableViewScrollPositionMiddle];
}

- (void)highlightLeaveBar:(BOOL)on {
    self.leaveBar.backgroundColor = on ? [UIColor colorWithRed:0.25 green:0.4 blue:0.85 alpha:1]
                                       : [UIColor colorWithWhite:0.12 alpha:0.97];
}

#pragma mark - Playlists

// Sizes the list for the current level and shows/hides the pinned bar (Leave playlist, or Cancel in the picker).
- (void)layoutList {
    BOOL bar = [self hasBar];
    CGRect c = self.coverRect;
    self.table.frame = bar ? CGRectMake(c.origin.x, c.origin.y + kBarH, c.size.width, c.size.height - kBarH) : c;
    self.leaveBar.hidden = self.table.hidden || !bar;
    if ([self inPicker]) {
        [self.leaveBtn setTitle:@"\u2039  Cancel" forState:UIControlStateNormal];
        self.leaveName.text = [self displayNameForPath:self.pickerSong];
    } else {
        [self.leaveBtn setTitle:@"\u2039  Leave playlist" forState:UIControlStateNormal];
        self.leaveName.text = [self inPlaylist] ? self.playlists[self.openPlaylist][@"name"] : @"";
    }
    [self highlightLeaveBar:NO];
}

- (void)setListVisible:(BOOL)visible {
    self.table.hidden = !visible;
    self.leaveBar.hidden = !visible || ![self hasBar];
}

- (void)barTapped {
    if ([self inPicker]) [self closePicker];
    else [self leavePlaylist];
}

- (void)enterPlaylist:(NSInteger)index {
    if (index < 0 || index >= (NSInteger)self.playlists.count) return;
    self.openPlaylist = index;
    [self layoutList];
    [self.table reloadData];
    NSArray *songs = [self openSongs];
    NSInteger start = 0;
    if (self.currentPath) {
        NSUInteger i = [songs indexOfObject:self.currentPath];
        if (i != NSNotFound) start = (NSInteger)i;     // open on the song that is playing, if it is in here
    }
    [self selectRow:(songs.count > 0 ? start : -1)];
}

- (void)leavePlaylist {
    if (![self inPlaylist]) return;
    NSInteger row = self.openPlaylist + 1;             // land back on the playlist we just left
    self.openPlaylist = -1;
    [self layoutList];
    [self.table reloadData];
    [self selectRow:row];
}

#pragma mark - Options (hold the center button, or touch and hold a row)

- (void)centerHeld {
    self.holdTimer = nil;
    self.held = YES;
    [self showOptionsForSelectedRow];
}

- (void)tableLongPress:(UILongPressGestureRecognizer *)g {
    if (g.state != UIGestureRecognizerStateBegan) return;
    NSIndexPath *ip = [self.table indexPathForRowAtPoint:[g locationInView:self.table]];
    if (!ip) return;
    [self selectRow:ip.row];
    [self showOptionsForSelectedRow];
}

- (void)showOptionsForSelectedRow {
    if (self.table.hidden || [self inPicker]) return;
    if ([self inPlaylist]) {
        NSArray *songs = [self openSongs];
        if (self.selectedRow >= 0 && self.selectedRow < (NSInteger)songs.count) [self openPickerForSong:songs[self.selectedRow]];
        return;
    }
    NSInteger i = self.selectedRow - 1;                 // top level: hold a playlist to delete it
    if (i < 0 || i >= (NSInteger)self.playlists.count) return;
    NSDictionary *pl = self.playlists[i];
    if (pl[@"user"]) [self confirmDeleteUserPlaylist:[pl[@"user"] integerValue] name:pl[@"name"]];
    else [self showHUD:@"Can't delete this one"];
}

- (void)openPickerForSong:(NSString *)song {
    self.pickerReturnRow = self.selectedRow;
    self.pickerSong = song;
    NSMutableArray *rows = [NSMutableArray array];
    NSDictionary *cur = [self inPlaylist] ? self.playlists[self.openPlaylist] : nil;
    if (cur[@"user"])
        [rows addObject:@{ @"type": @"remove", @"title": [NSString stringWithFormat:@"Remove from %@", cur[@"name"]] }];
    for (NSDictionary *pl in self.playlists) {
        if (!pl[@"user"]) continue;
        BOOL has = [pl[@"songs"] containsObject:song];
        [rows addObject:@{ @"type": @"add", @"user": pl[@"user"], @"name": pl[@"name"], @"has": @(has),
                           @"title": [NSString stringWithFormat:@"%@%@", has ? @"\u2713 " : @"Add to ", pl[@"name"]] }];
    }
    [rows addObject:@{ @"type": @"new", @"title": @"+  New playlist\u2026" }];
    self.pickerRows = rows;
    [self layoutList];
    [self.table reloadData];
    [self selectRow:0];
}

- (void)closePicker {
    self.pickerSong = nil;
    self.pickerRows = nil;
    NSInteger row = self.pickerReturnRow;
    [self refreshLibrary];
    [self layoutList];
    [self.table reloadData];
    [self selectRow:row];
}

- (void)activatePickerRow {
    if (self.selectedRow < 0 || self.selectedRow >= (NSInteger)self.pickerRows.count) return;
    NSDictionary *r = self.pickerRows[self.selectedRow];
    NSString *type = r[@"type"];
    NSString *song = self.pickerSong;

    if ([type isEqualToString:@"new"]) {
        self.pendingSong = song;
        [self askNewPlaylistName];
    } else if ([type isEqualToString:@"remove"]) {
        NSInteger u = [self.playlists[self.openPlaylist][@"user"] integerValue];
        [self.userPlaylists[u][@"songs"] removeObject:song];
        [self saveUserPlaylists];
        [self closePicker];
        [self showHUD:@"Removed"];
    } else {
        NSInteger u = [r[@"user"] integerValue];
        if ([r[@"has"] boolValue]) { [self showHUD:[NSString stringWithFormat:@"Already in %@", r[@"name"]]]; return; }
        [self.userPlaylists[u][@"songs"] addObject:song];
        [self saveUserPlaylists];
        [self closePicker];
        [self showHUD:[NSString stringWithFormat:@"Added to %@", r[@"name"]]];
    }
}

#pragma mark - Playback

// Plays a song of the queue, wrapping around at both ends.
- (void)playQueueIndex:(NSInteger)idx {
    NSInteger n = (NSInteger)self.queue.count;
    if (n == 0) return;
    if (idx < 0) idx = n - 1;
    if (idx >= n) idx = 0;
    [self playPath:self.queue[idx]];
}

- (NSInteger)queueIndexOfCurrent {
    if (!self.currentPath) return -1;
    NSUInteger i = [self.queue indexOfObject:self.currentPath];
    return i == NSNotFound ? -1 : (NSInteger)i;
}

- (void)playPath:(NSString *)path {
    NSError *err = nil;
    AVAudioPlayer *p = [[AVAudioPlayer alloc] initWithContentsOfURL:[NSURL fileURLWithPath:path] error:&err];
    if (!p) {
        self.titleLabel.text = @"Can't play file";
        self.albumLabel.text = [self displayNameForPath:path];
        return;
    }
    [self.player stop];
    self.player = p;
    self.player.delegate = self;
    self.player.volume = self.volume;
    [self.player prepareToPlay];
    [self.player play];
    self.currentPath = path;
    [self updateNowPlayingInfoForPath:path];
}

- (UIImage *)artworkFromItem:(AVMetadataItem *)item {
    id v = item.value;
    NSData *data = nil;
    if ([v isKindOfClass:[NSData class]]) data = v;
    else if ([v isKindOfClass:[NSDictionary class]]) data = [(NSDictionary *)v objectForKey:@"data"];
    else if (item.dataValue) data = item.dataValue;
    return data ? [UIImage imageWithData:data] : nil;
}

- (void)updateNowPlayingInfoForPath:(NSString *)path {
    NSString *title = nil, *artist = nil, *album = nil;
    UIImage *art = nil;
    AVURLAsset *asset = [AVURLAsset URLAssetWithURL:[NSURL fileURLWithPath:path] options:nil];
    for (AVMetadataItem *item in asset.commonMetadata) {
        NSString *key = item.commonKey;
        if ([key isEqualToString:@"title"]) title = item.stringValue;
        else if ([key isEqualToString:@"artist"]) artist = item.stringValue;
        else if ([key isEqualToString:@"albumName"]) album = item.stringValue;
        else if ([key isEqualToString:@"artwork"] && !art) art = [self artworkFromItem:item];
    }
    if (title.length == 0) title = [self displayNameForPath:path];

    NSString *sub;
    if (artist.length && album.length) sub = [NSString stringWithFormat:@"%@ \u2014 %@", artist, album];
    else if (album.length) sub = album;
    else if (artist.length) sub = artist;
    else sub = @"Unknown album";

    self.titleLabel.text = title;
    self.albumLabel.text = sub;
    self.coverView.image = art;
    self.coverPlaceholder.hidden = (art != nil);

    NSMutableDictionary *info = [NSMutableDictionary dictionary];
    info[MPMediaItemPropertyTitle] = title;
    if (artist) info[MPMediaItemPropertyArtist] = artist;
    if (album) info[MPMediaItemPropertyAlbumTitle] = album;
    info[MPMediaItemPropertyPlaybackDuration] = @(self.player.duration);
    info[MPNowPlayingInfoPropertyElapsedPlaybackTime] = @(self.player.currentTime);
    info[MPNowPlayingInfoPropertyPlaybackRate] = @(1.0);
    [MPNowPlayingInfoCenter defaultCenter].nowPlayingInfo = info;
}

- (void)togglePlayPause {
    if (!self.player) {
        if ([self inPlaylist] && [self openSongs].count > 0) {     // list open inside a playlist: play from the highlighted song
            self.queue = [self openSongs];
            self.queueName = self.playlists[self.openPlaylist][@"name"];
            [self playQueueIndex:MAX(0, self.selectedRow)];
        } else {
            [self playQueueIndex:0];
        }
        return;
    }
    if (self.player.playing) [self.player pause]; else [self.player play];
}

- (void)nextTrack { [self playQueueIndex:[self queueIndexOfCurrent] + 1]; }

- (void)previousTrack {
    if (self.player && self.player.currentTime > 3.0) {
        self.player.currentTime = 0;
    } else {
        NSInteger i = [self queueIndexOfCurrent];
        [self playQueueIndex:(i < 0 ? 0 : i - 1)];
    }
}

- (void)audioPlayerDidFinishPlaying:(AVAudioPlayer *)player successfully:(BOOL)flag {
    if (flag) [self nextTrack];
}

- (void)remoteControlReceivedWithEvent:(UIEvent *)event {
    if (event.type != UIEventTypeRemoteControl) return;
    switch (event.subtype) {
        case UIEventSubtypeRemoteControlPlay:
        case UIEventSubtypeRemoteControlPause:
        case UIEventSubtypeRemoteControlTogglePlayPause: [self togglePlayPause]; break;
        case UIEventSubtypeRemoteControlNextTrack: [self nextTrack]; break;
        case UIEventSubtypeRemoteControlPreviousTrack: [self previousTrack]; break;
        default: break;
    }
}

#pragma mark - UI updates

static NSString *FormatTime(NSTimeInterval t) {
    if (t < 0 || isnan(t)) t = 0;
    int s = (int)t;
    return [NSString stringWithFormat:@"%d:%02d", s / 60, s % 60];
}

- (void)tick {
    if (!self.player) return;
    NSTimeInterval cur = self.player.currentTime, dur = self.player.duration;
    self.elapsedLabel.text = FormatTime(cur);
    self.remainingLabel.text = [@"-" stringByAppendingString:FormatTime(dur - cur)];
    self.progress.progress = dur > 0 ? (float)(cur / dur) : 0;
}

- (void)showHUD:(NSString *)text {
    CGFloat w = MIN(self.coverRect.size.width - 16.0, MAX(120.0, [text sizeWithFont:self.hudLabel.font].width + 28.0));
    self.hudLabel.frame = CGRectMake(CGRectGetMidX(self.coverRect) - w / 2.0, CGRectGetMidY(self.coverRect) - 17.0, w, 34.0);
    self.hudLabel.text = text;
    self.hudLabel.alpha = 1;
    [UIView animateWithDuration:0.6 delay:0.8 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
        self.hudLabel.alpha = 0;
    } completion:nil];
}

- (void)toggleMenu {
    if (!self.table.hidden) { [self setListVisible:NO]; return; }
    [self refreshLibrary];                      // picks up songs added since the last time
    [self setListVisible:YES];
    [self layoutList];
    [self.table reloadData];
    if ([self inPlaylist]) {
        NSUInteger i = self.currentPath ? [[self openSongs] indexOfObject:self.currentPath] : NSNotFound;
        [self selectRow:(i != NSNotFound ? (NSInteger)i : ([self openSongs].count > 0 ? 0 : -1))];
    } else {
        NSInteger row = 1;                      // highlight the playlist that is playing
        for (NSUInteger k = 0; k < self.playlists.count; k++)
            if ([self.playlists[k][@"name"] isEqualToString:self.queueName]) { row = (NSInteger)k + 1; break; }
        [self selectRow:row];
    }
}

#pragma mark - Click wheel touches

- (WheelZone)zoneForPoint:(CGPoint)pt {
    CGPoint c = [self wheelCenter];
    CGFloat dx = pt.x - c.x, dy = pt.y - c.y;
    CGFloat r = sqrt(dx * dx + dy * dy);
    if (r > [self wheelRadius]) return WheelZoneNone;
    if (r <= [self centerRadius]) return WheelZoneCenter;
    if (fabs(dx) > fabs(dy)) return dx < 0 ? WheelZonePrev : WheelZoneNext;
    return dy < 0 ? WheelZoneMenu : WheelZonePlay;
}

- (CGFloat)angleForPoint:(CGPoint)pt {
    CGPoint c = [self wheelCenter];
    return atan2(pt.y - c.y, pt.x - c.x);
}

- (void)touchesBegan:(NSSet *)touches withEvent:(UIEvent *)event {
    if (self.activeTouch) return;
    UITouch *t = [touches anyObject];
    CGPoint pt = [t locationInView:self.view];
    WheelZone z = [self zoneForPoint:pt];
    if (z == WheelZoneNone) return;

    self.activeTouch = t;
    self.downZone = z;
    self.rotating = NO;
    self.totalRotation = 0;
    self.rotationAccumulator = 0;
    self.seeking = NO;
    self.held = NO;
    self.lastAngle = [self angleForPoint:pt];

    if (z == WheelZonePrev || z == WheelZoneNext) {
        [self.holdTimer invalidate];
        self.holdTimer = [NSTimer scheduledTimerWithTimeInterval:0.5 target:self selector:@selector(beginSeek) userInfo:nil repeats:NO];
    }
    if (z == WheelZoneCenter && !self.table.hidden) {      // hold the center button: options for the highlighted row
        [self.holdTimer invalidate];
        self.holdTimer = [NSTimer scheduledTimerWithTimeInterval:0.6 target:self selector:@selector(centerHeld) userInfo:nil repeats:NO];
    }
}

- (void)touchesMoved:(NSSet *)touches withEvent:(UIEvent *)event {
    if (!self.activeTouch || ![touches containsObject:self.activeTouch]) return;
    CGPoint pt = [self.activeTouch locationInView:self.view];
    CGPoint c = [self wheelCenter];
    CGFloat dx = pt.x - c.x, dy = pt.y - c.y;
    CGFloat r = sqrt(dx * dx + dy * dy);
    if (r < [self centerRadius] * 0.6) return;   // ignore wobble inside the center button

    CGFloat a = [self angleForPoint:pt];
    CGFloat d = a - self.lastAngle;
    while (d > M_PI) d -= 2 * M_PI;
    while (d < -M_PI) d += 2 * M_PI;
    self.lastAngle = a;
    self.totalRotation += d;

    if (!self.rotating && fabs(self.totalRotation) > 0.35) {
        self.rotating = YES;
        [self.holdTimer invalidate];
        self.holdTimer = nil;
    }
    if (self.rotating && !self.seeking) [self applyRotation:d];
}

- (void)applyRotation:(CGFloat)delta {
    if (!self.table.hidden) {
        // scroll the list: one row per 25 degrees
        self.rotationAccumulator += delta;
        CGFloat step = 25.0 * M_PI / 180.0;
        while (self.rotationAccumulator > step) { self.rotationAccumulator -= step; [self selectRow:self.selectedRow + 1]; }
        while (self.rotationAccumulator < -step) { self.rotationAccumulator += step; [self selectRow:self.selectedRow - 1]; }
    } else {
        // volume: one and a half turns from 0 to 100 percent
        self.volume = MAX(0.0f, MIN(1.0f, self.volume + (float)(delta / (3.0 * M_PI))));
        self.player.volume = self.volume;
        [self showHUD:[NSString stringWithFormat:@"Volume %d%%", (int)roundf(self.volume * 100)]];
    }
}

- (void)beginSeek {
    self.seeking = YES;
    [self.seekTimer invalidate];
    self.seekTimer = [NSTimer scheduledTimerWithTimeInterval:0.15 target:self selector:@selector(seekStep) userInfo:nil repeats:YES];
}

- (void)seekStep {
    if (!self.player) return;
    NSTimeInterval step = (self.downZone == WheelZoneNext) ? 4.0 : -4.0;
    NSTimeInterval t = self.player.currentTime + step;
    t = MAX(0, MIN(t, self.player.duration - 0.5));
    self.player.currentTime = t;
    [self tick];
}

- (void)finishTouch:(UITouch *)touch cancelled:(BOOL)cancelled {
    [self.holdTimer invalidate]; self.holdTimer = nil;
    [self.seekTimer invalidate]; self.seekTimer = nil;

    BOOL wasSeeking = self.seeking;
    BOOL wasRotating = self.rotating;
    WheelZone downZone = self.downZone;
    CGPoint pt = [touch locationInView:self.view];
    WheelZone upZone = [self zoneForPoint:pt];

    BOOL wasHeld = self.held;
    self.activeTouch = nil;
    self.seeking = NO;
    self.rotating = NO;
    self.held = NO;

    if (cancelled || wasSeeking || wasRotating || wasHeld) return;
    if (upZone != downZone) return;

    switch (downZone) {
        case WheelZoneMenu: [self toggleMenu]; break;
        case WheelZonePlay: [self togglePlayPause]; break;
        case WheelZonePrev: [self previousTrack]; break;
        case WheelZoneNext: [self nextTrack]; break;
        case WheelZoneCenter:
            if (!self.table.hidden) [self activateSelectedRow];
            else [self togglePlayPause];
            break;
        default: break;
    }
}

- (void)touchesEnded:(NSSet *)touches withEvent:(UIEvent *)event {
    if (self.activeTouch && [touches containsObject:self.activeTouch]) [self finishTouch:self.activeTouch cancelled:NO];
}

- (void)touchesCancelled:(NSSet *)touches withEvent:(UIEvent *)event {
    if (self.activeTouch && [touches containsObject:self.activeTouch]) [self finishTouch:self.activeTouch cancelled:YES];
}

@end
