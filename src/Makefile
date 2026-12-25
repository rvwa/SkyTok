TARGET := iphone:clang:16.5:15.0
ARCHS = arm64
INSTALL_TARGET_PROCESSES = TikTok

include $(THEOS)/makefiles/common.mk

TWEAK_NAME = SkyTok

SkyTok_FILES = Tweak.x \
                  UI/Components/CLDStickerPicker.m \
                  Core/CLDLogger.m Core/CLDPicture.m Core/CLDResponseSig.m \
                  Features/Debug/CLDCrashCatch.m Features/Debug/CLDRun.c Features/Debug/CLDAutoReport.m Features/Debug/CLDLayoutGuard.m Features/Debug/CLDReportConsent.m Features/Debug/CLDCrashPrompt.m Features/Debug/CLDTouchWatch.x Features/Debug/CLDUICheck.m Features/Camera/CLDColorFlash.x Features/Camera/CLDCameraFPS.x Features/Inbox/CLDInboxM3.x \
                  Features/Debug/CLDFollowLog.x \
                  Features/Fun/CLDParticles.x \
                  Features/M3/CLDRipple.x \
                  Core/CLDFiles.m Core/CLDLeash.m Core/CLDRes.m \
                  UI/CLDAdminViewController.m UI/CLDAdminSheet.m UI/CLDAdminSkyID.m UI/CLDPromoAdmin.m \
                  UI/Components/CLDSwiftGlass.m \
                  UI/Components/CLDNickFontGrid.m \
                  UI/Components/CLDTileGrid.m \
                  UI/Components/CLDSeedStrip.m \
                  UI/Components/CLDGlyph.m \
                  UI/Components/CLDTouch.m \
                  UI/Components/CLDBento.m \
                  UI/Components/CLDSponsorDemo.m \
                  Features/Video/CLDExactDates.x \
                  Features/Video/CLDAdaptiveUI.x \
                  Core/CLDLoc.m \
                  Core/CLDSettings.m \
                  Core/CLDFast.m \
                  Core/CLDUpdate.m Core/CLDRemoteConfig.m \
                  Core/CLDRebind.c \
                  Features/Guard/CLDBrandLock.m \
                  Features/Guard/CLDMachHash.c \
                  Features/Guard/CLDIntegrity.m \
                  Features/Guard/CLDVersionGate.m \
                  Theme/CLDTheme.m \
                  Theme/CLDHostTheme.m Theme/CLDMenuFont.m UI/Components/CLDM3Motion.m UI/Components/CLDNeeds.m UI/Components/CLDPageFlow.m UI/Components/CLDPlayMorph.m UI/Components/CLDMenuTurn.m UI/Components/CLDSpringButton.m Features/Music/CLDPlayerKit.m Features/Music/CLDTune.m Features/Music/CLDSoundHero.m Features/Music/CLDSoundTurn.m UI/Components/CLDM3Home.m UI/Components/CLDM3Pictures.m UI/Components/CLDM3Foot.m UI/Components/CLDM3Clock.m UI/Components/CLDM3Table.m \
                  Features/Badges/CLDLiftSubject.m \
                  Theme/CLDShapes.m \
                  Theme/CLDDotFont.m \
                  UI/Components/CLDSparkChip.m \
                  UI/Components/CLDHomeParts.m \
                  UI/Components/CLDSectionArt.m \
                  UI/Components/CLDGlassPlate.m \
                  UI/Components/CLDMetalGlass.m \
                  UI/Components/CLDSurfaceView.m \
                  UI/Components/CLDRowView.m \
                  UI/Components/CLDPreviewArt.m \
                  UI/Components/CLDLivePreview.m UI/Components/CLDWavyRing.m \
                  UI/Components/CLDSheet.m \
                  UI/Components/CLDPickerHost.m \
                  UI/CLDSettingsViewController.m \
                  Features/Download/CLDDownloader.m \
                  Features/Typing/CLDTypingAnim.m \
                  Features/Typing/CLDCaret.m \
                  Features/Typing/CLDDust.m \
                  Features/Ghost/CLDGhostHook.x \
                  Features/Download/CLDDownloadHUD.m \
                  Features/OLED/CLDBurnInGuard.x \
                  Features/Fonts/CLDFontHook.x \
                  Features/Avatar/CLDAvatarHook.x \
                  Features/Avatar/CLDThoughts.x \
                  Features/Video/CLDFillHook.x \
                  Features/Video/CLDSeekWave.x \
                  Features/Theme/CLDAccentTint.x \
                  Features/Comments/CLDCommentTools.x \
                  Features/Like/CLDLikeMorph.x \
                  Features/M3/CLDM3Hook.x \
                  Features/M3/CLDBarStill.x \
                  Features/M3/CLDBarLive.x \
                  Features/Loader/CLDMorphLoader.m \
                  Features/Loader/CLDLoaderHook.x \
                  Features/Badges/CLDRegistry.m \
                  Features/Badges/CLDBadgeView.m Features/Badges/CLDNickFX.m \
                  Features/Badges/CLDBadgeHook.x \
                  Features/Badges/CLDWhose.m Features/Badges/CLDNameTail.m \
                  Features/Brand/CLDBrandHook.x Features/Music/CLDSoundPage.x \
                  Features/Region/CLDRegionHook.x \
                  Features/Privacy/CLDPrivacy.x \
                  Features/Video/CLDRememberSpeed.m \
                  Features/Like/CLDStoryLikeCount.x \
                  Features/Comments/CLDCommentBackground.x \
                  Features/Video/CLDBeatHaptics.x \
                  Features/Video/CLDSponsorSkip.x \
                  Features/Video/CLDSponsorEditor.m \
                  Features/Video/CLDSponsorAudio.m \
                  Features/Video/CLDHear.m \
                  UI/CLDFlagsEditor.m \
                  Features/Inbox/CLDChatLook.x Features/Inbox/CLDChatScrimFix.x Features/Inbox/CLDChatFolders.x \
                  Features/Video/CLDAmbient.x \
                  Features/Video/CLDAntiHDR.x Features/Video/CLDBackgroundVideo.x \
                  Features/Video/CLDEngineAudioTap.x \
                  Features/Video/CLDStickerBubbleFix.x \
                  Features/Video/CLDStoryTag.x \
                  Features/Video/CLDNoVisualSearch.x \
                  Features/Video/CLDFullNumbers.x Features/Profile/CLDProfileMusic.m Features/Profile/CLDProfileStickers.m Features/Notifications/CLDNotifySettings.x \
                  Features/Streak/CLDStreak.m \
                  Features/Streak/CLDRuntimeScanner.m \
                  Features/Streak/CLDStreakHook.x \
                  Features/Streak/CLDStreakWake.x \
                  Features/Auth/CLDAuthFix.x \
                  Features/Auth/CLDKeychainFix.x Features/Auth/CLDStoreKitQuiet.x \
                  Features/Auth/CLDBundleIdentity.x \
                  Features/Auth/CLDBundleCheck.m \
                  Hooks/CLDSettingsEntryHook.x \
                  Hooks/CLDDownloadHook.x \
                  Hooks/CLDAdHook.x \
                  Features/Fun/CLDZeroG.x \
                  Features/Fun/CLDProMotion.x \
                  Features/Theme/CLDGlassSurfaces.x \
                  Features/Theme/CLDTikTokGlass.x \
                  Features/Fun/CLDMotionCues.x \
                  Features/Video/CLDFeedButtons.x \
                  Features/Fun/CLDKonata.x \
                  Features/Fun/CLDMotionBlur.x Features/Fun/CLDPranks.x \
                  Features/Inbox/CLDMessageTime.x Features/Inbox/CLDInAppPushText.x \
                  UI/Components/CLDInfoCard.m \
                  UI/Components/CLDColorPicker.m UI/Components/CLDNickGradEditor.m \
                  UI/Components/CLDField.m UI/Components/CLDPanel.m \
                  Features/Video/CLDVideoMeta.x \
                  Features/Video/CLDVideoStats.m \
                  Features/Video/CLDCoverCount.x Features/Video/CLDFeedColumn.x Features/Video/CLDRoundCovers.x \
                  Features/Inbox/CLDReadAll.x \
                  Features/Comments/CLDStickerSaver.m Features/Comments/CLDStickerPanelDownload.x \
                  Features/Inbox/CLDChatGlow.x \
                  Features/Inbox/CLDSkylightTap.x \
                  Features/Links/CLDSafariLinks.x \
                  Features/Video/CLDDescInfo.x \
                  Features/M3/CLDProfileTabs.x Features/M3/CLDProfileLook.x \
                  Features/Fun/CLDExtras.x \
                  Features/Fun/CLDOwnRepost.x \
                  Features/Fonts/CLDEmojiFont.x \
                  Features/Fonts/CLDCBDT.m \
                  Features/Badges/CLDSocial.m Features/Badges/CLDAdminDevice.m Features/Badges/CLDVerify.x Features/Badges/CLDPromo.m Features/Badges/CLDPeerBadges.m Features/Badges/CLDNickFont.m Features/Music/CLDMusicHub.m Features/Badges/CLDGrantNotice.m Features/Links/CLDPatcherAccount.m Features/Links/CLDSkyID.m                    Features/M3/CLDFeedTopTabs.x                   Features/Badges/CLDNoticeNames.x                   Features/Fun/CLDLinkOpen.x \
                  Features/Badges/CLDRecPlaque.x \
                  Features/Debug/CLDSheetWatch.x \
                  Features/Debug/CLDFlex.x \
                  Features/Video/CLDProfileBannerPlay.x \
                  Features/M3/CLDHideUI.x \
                  Features/Fun/CLDMotionFX.x

SkyTok_CFLAGS = -fobjc-arc -include Core/CLDFast.h -I. -ICore -ITheme -IUI -IUI/Components -IFeatures/Download -IFeatures/OLED -IFeatures/Fonts -IFeatures/Avatar -IFeatures/Badges -IFeatures/Region -IFeatures/Streak -IFeatures/Auth -IFeatures/Loader -IFeatures/Fun -IFeatures/Guard -IFeatures/Music -Wno-deprecated-declarations -fvisibility=hidden -Os
SkyTok_LDFLAGS = -Wl,-dead_strip
SkyTok_LIBRARIES = z
SkyTok_FRAMEWORKS = MetricKit Network CoreHaptics UIKit Foundation Metal UserNotifications QuartzCore Photos CoreTelephony Security AVFoundation CoreText UniformTypeIdentifiers PhotosUI CoreMotion ImageIO CoreVideo CoreMedia AVKit Vision CoreImage AudioToolbox Accelerate Speech LocalAuthentication MediaPlayer StoreKit

include $(THEOS_MAKE_PATH)/tweak.mk
