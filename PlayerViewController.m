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
@property (nonatomic, strong) NSMutableArray *songs;   // array of file paths
@property (nonatomic, strong) AVAudioPlayer *player;
@property (nonatomic, assign) NSInteger currentIndex;  // index into songs
@property (nonatomic, assign) NSInteger selectedRow;   // table row (row 0 = theme, rows 1... = songs)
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

    self.volume = 0.8f;
    self.songs = [NSMutableArray array];
    self.currentIndex = -1;
    [self scanForSongs];

    AVAudioSession *session = [AVAudioSession sharedInstance];
    [session setCategory:AVAudioSessionCategoryPlayback error:nil];
    [session setActive:YES error:nil];
    [[UIApplication sharedApplication] beginReceivingRemoteControlEvents];
    [self becomeFirstResponder];

    if (self.songs.count == 0) {
        self.titleLabel.text = @"No songs found";
        self.albumLabel.text = @"Put .mp3 files in /var/mobile/Music";
    } else {
        self.titleLabel.text = @"ClickPod";
        self.albumLabel.text = [NSString stringWithFormat:@"%lu songs", (unsigned long)self.songs.count];
    }
    [self.table reloadData];
    [self selectRow:(self.songs.count > 0 ? 1 : 0)];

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

- (void)scanForSongs {
    NSArray *dirs = @[ @"/var/mobile/Music",
                       @"/var/mobile/Media/Music",
                       @"/var/mobile/Media/Downloads",
                       [NSSearchPathForDirectoriesInDomains(NSDocumentDirectory, NSUserDomainMask, YES) firstObject] ];
    NSSet *exts = [NSSet setWithObjects:@"mp3", @"m4a", @"aac", @"wav", @"aif", @"aiff", nil];
    NSFileManager *fm = [NSFileManager defaultManager];
    NSMutableSet *seen = [NSMutableSet set];
    for (NSString *dir in dirs) {
        if (!dir) continue;
        NSDirectoryEnumerator *en = [fm enumeratorAtPath:dir];
        NSString *rel;
        while ((rel = [en nextObject])) {
            if (![exts containsObject:[[rel pathExtension] lowercaseString]]) continue;
            NSString *full = [dir stringByAppendingPathComponent:rel];
            if ([seen containsObject:full]) continue;
            [seen addObject:full];
            [self.songs addObject:full];
        }
    }
    [self.songs sortUsingComparator:^NSComparisonResult(NSString *a, NSString *b) {
        return [[a lastPathComponent] caseInsensitiveCompare:[b lastPathComponent]];
    }];
}

- (NSString *)displayNameForPath:(NSString *)path {
    return [[path lastPathComponent] stringByDeletingPathExtension];
}

#pragma mark - Table (row 0 = theme switch, then the songs)

- (NSInteger)tableView:(UITableView *)tv numberOfRowsInSection:(NSInteger)s { return self.songs.count + 1; }

- (UITableViewCell *)tableView:(UITableView *)tv cellForRowAtIndexPath:(NSIndexPath *)ip {
    UITableViewCell *c = [tv dequeueReusableCellWithIdentifier:@"c"];
    if (!c) {
        c = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:@"c"];
        c.backgroundColor = [UIColor clearColor];
        c.textLabel.textColor = [UIColor whiteColor];
        c.textLabel.font = [UIFont systemFontOfSize:15];
        UIView *sel = [[UIView alloc] init];
        sel.backgroundColor = [UIColor colorWithRed:0.25 green:0.4 blue:0.85 alpha:1];
        c.selectedBackgroundView = sel;
    }
    if (ip.row == 0) {
        c.textLabel.text = [NSString stringWithFormat:@"Theme: %@  \u203A", self.theme == 1 ? @"Black" : @"Blue"];
        c.textLabel.font = [UIFont boldSystemFontOfSize:15];
    } else {
        c.textLabel.text = [self displayNameForPath:self.songs[ip.row - 1]];
        c.textLabel.font = [UIFont systemFontOfSize:15];
    }
    return c;
}

- (void)tableView:(UITableView *)tv didSelectRowAtIndexPath:(NSIndexPath *)ip {
    self.selectedRow = ip.row;
    [self activateSelectedRow];
}

- (void)activateSelectedRow {
    if (self.selectedRow == 0) {
        [self toggleTheme];
    } else {
        [self playIndex:self.selectedRow - 1];
        self.table.hidden = YES;
    }
}

- (void)selectRow:(NSInteger)row {
    NSInteger count = (NSInteger)self.songs.count + 1;
    row = MAX(0, MIN(row, count - 1));
    self.selectedRow = row;
    NSIndexPath *ip = [NSIndexPath indexPathForRow:row inSection:0];
    [self.table selectRowAtIndexPath:ip animated:NO scrollPosition:UITableViewScrollPositionMiddle];
}

#pragma mark - Playback

- (void)playIndex:(NSInteger)idx {
    if (self.songs.count == 0) return;
    if (idx < 0) idx = (NSInteger)self.songs.count - 1;
    if (idx >= (NSInteger)self.songs.count) idx = 0;

    NSString *path = self.songs[idx];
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
    self.currentIndex = idx;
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
        [self playIndex:MAX(0, self.selectedRow - 1)];
        return;
    }
    if (self.player.playing) [self.player pause]; else [self.player play];
}

- (void)nextTrack { [self playIndex:self.currentIndex + 1]; }

- (void)previousTrack {
    if (self.player && self.player.currentTime > 3.0) {
        self.player.currentTime = 0;
    } else {
        [self playIndex:self.currentIndex - 1];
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
    self.hudLabel.text = text;
    self.hudLabel.alpha = 1;
    [UIView animateWithDuration:0.6 delay:0.8 options:UIViewAnimationOptionBeginFromCurrentState animations:^{
        self.hudLabel.alpha = 0;
    } completion:nil];
}

- (void)toggleMenu {
    self.table.hidden = !self.table.hidden;
    if (!self.table.hidden) {
        [self.table reloadData];
        [self selectRow:(self.currentIndex >= 0 ? self.currentIndex + 1 : MAX(self.selectedRow, 0))];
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
    self.lastAngle = [self angleForPoint:pt];

    if (z == WheelZonePrev || z == WheelZoneNext) {
        [self.holdTimer invalidate];
        self.holdTimer = [NSTimer scheduledTimerWithTimeInterval:0.5 target:self selector:@selector(beginSeek) userInfo:nil repeats:NO];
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

    self.activeTouch = nil;
    self.seeking = NO;
    self.rotating = NO;

    if (cancelled || wasSeeking || wasRotating) return;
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
