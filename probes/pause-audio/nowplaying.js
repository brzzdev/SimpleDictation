ObjC.import('Foundation');
$.NSBundle.bundleWithPath('/System/Library/PrivateFrameworks/MediaRemote.framework/').load;
const R = $.NSClassFromString('MRNowPlayingRequest');
const c = R.localNowPlayingPlayerPath.client;
const show = v => { try { return ObjC.unwrap(v) } catch (e) { return '?' } };
`now playing: ${show(c.bundleIdentifier)} parent: ${show(c.parentApplicationBundleIdentifier)} playing: ${R.localIsPlaying}`;
