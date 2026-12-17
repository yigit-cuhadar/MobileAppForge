/// The look every Forge app shares: Material 3 themes built from one
/// [ForgePreset], the generic widgets, their line icons and the spacing
/// scale.
///
/// The app gives `MaterialApp` `ForgeTheme.light(preset)` as `theme` and
/// `ForgeTheme.dark(preset)` as `darkTheme` (without a preset,
/// [ForgePreset.slate]), and puts [KeyboardDismissal] around everything in
/// `MaterialApp.builder`. The package registers nothing in `sl`.
///
/// ## Theme
///
/// [ForgeTheme] turns a [ForgePreset] (a [ForgePalette] per brightness, the
/// sans and mono families, [ForgeRadii]) into ThemeData; [ForgePreset.slate]
/// uses the Geist fonts bundled here, whose few Greek letters are unmapped
/// so Greek text takes the system font whole: after a Geist upgrade, run
/// `tools/geist_greek.py`. An app ships one preset with no picker
/// for it; [AppearanceSetting] (light, dark, system) is the user's only look
/// setting. Screens use colour roles, never colours: most through the
/// `ColorScheme`, the rest through [ForgeStyle.of].
///
/// ## Widgets
///
/// - Actions and inputs: [ForgeButton], [ForgeIconButton], [ForgeTextField],
///   [ForgeNumberField], [ForgeSearchField], [ForgeSwitch],
///   [ForgeSegmentedControl], [ForgeChip].
/// - Page layout: [PageBody] keeps a page's content out of the horizontal
///   safe area and centred on a wide screen (an unfolded phone, landscape);
///   [CardColumns] lays a page's cards in two columns there. Every page
///   body sits in a [PageBody]; a [HeroStage] keeps its own content safe.
/// - Structure: [ForgeAppBar], [ForgeNavigationBar], [SurfaceCard],
///   [SectionCard], [SettingsGroup], [ListRow],
///   [LockedContent] (real content blurred behind a lock and one action).
/// - Overlays: [showForgeBottomSheet], [showForgeDialog], [showForgeMenu],
///   [showForgeSnackbar], [showChoiceSheet], [showNumberSheet]. A sheet opens
///   on the root navigator, so its content does not see providers placed
///   below it.
/// - States: [LoadingView] (skeletons, never a spinner), [ErrorView],
///   [EmptyView], [WorkingView].
/// - Data: [Chart], [MultiSeriesChart], [Sparkline], [TrendLine],
///   [StatTile], [UnitFigure], [ChangeTag], [Progress], [NumberedSteps],
///   [TrialTimeline], [PlanComparison].
/// - Whole screens: [SignInPage], [SplashScreen], [OnboardingQuestion],
///   [SubscriptionPlans], [PermissionPrompt]; page bodies [IntroCarousel]
///   (of [IntroSlide]s) and [ProgressChecklist], staged on a [HeroStage]
///   with [StageNote]s floating on it.
/// - Icons: [ForgeIcon] draws a [ForgeIcons] entry.
///
/// ## Spacing and navigation
///
/// [Gap] is the spacing scale; screens use it instead of literal numbers.
/// [AppPage] is a pushed route's page, whose iOS edge swipe still works on
/// a page that blocks popping. [UnsavedChangesScope] and
/// [UnsavedChangesGuard] let the router ask before a navigation drops a
/// page's unsaved changes.
library;

export 'src/app_locale.dart';
export 'src/app_page.dart';
export 'src/icons/forge_icon.dart';
export 'src/icons/forge_icons.dart';
export 'src/ground_status_bar.dart';
export 'src/keyboard_dismissal.dart';
export 'src/max_length_formatter.dart';
export 'src/number_text.dart';
export 'src/spacing.dart';
export 'src/theme/forge_palette.dart';
export 'src/theme/forge_preset.dart';
export 'src/theme/forge_style.dart';
export 'src/theme/forge_theme.dart';
export 'src/unsaved_changes.dart';
export 'src/widgets/appearance_setting.dart';
export 'src/widgets/band_bar.dart';
export 'src/widgets/before_after_slider.dart';
export 'src/widgets/benefit_list.dart';
export 'src/widgets/chart.dart' show Chart, ChartBar;
export 'src/widgets/choice_grid.dart';
export 'src/widgets/choice_sheet.dart';
export 'src/widgets/color_key.dart';
export 'src/widgets/day_bars.dart';
export 'src/widgets/day_circle.dart' show DayState;
export 'src/widgets/forge_app_bar.dart';
export 'src/widgets/forge_bottom_action_bar.dart';
export 'src/widgets/forge_bottom_sheet.dart';
export 'src/widgets/forge_button.dart';
export 'src/widgets/forge_check_sheet.dart';
export 'src/widgets/forge_chip.dart';
export 'src/widgets/forge_dialog.dart';
export 'src/widgets/forge_grabber.dart';
export 'src/widgets/forge_icon_button.dart';
export 'src/widgets/forge_menu.dart';
export 'src/widgets/forge_navigation_bar.dart';
export 'src/widgets/forge_search_field.dart';
export 'src/widgets/forge_segmented_control.dart';
export 'src/widgets/forge_slider.dart' show ForgeSlider;
export 'src/widgets/forge_snackbar.dart';
export 'src/widgets/forge_switch.dart' hide CheckboxMark;
export 'src/widgets/forge_tag.dart';
export 'src/widgets/forge_text_field.dart';
export 'src/widgets/hero_stage.dart';
export 'src/widgets/intro_carousel.dart' hide StagedPage;
export 'src/widgets/link_account_sheet.dart';
export 'src/widgets/locked_content.dart';
export 'src/widgets/list_row.dart' hide ListRowFlush;
export 'src/widgets/mini_bar.dart';
export 'src/widgets/month_grid.dart';
export 'src/widgets/multi_series_chart.dart';
export 'src/widgets/notice_banner.dart';
export 'src/widgets/number_picker.dart';
export 'src/widgets/number_sheet.dart';
export 'src/widgets/numbered_steps.dart';
export 'src/widgets/onboarding_question.dart';
export 'src/widgets/page_body.dart';
export 'src/widgets/or_divider.dart';
export 'src/widgets/period_selector.dart';
export 'src/widgets/permission_prompt.dart';
export 'src/widgets/photo_tile.dart' show PhotoTile;
export 'src/widgets/plan_card.dart';
export 'src/widgets/plan_comparison.dart';
export 'src/widgets/profile_header.dart';
export 'src/widgets/progress.dart';
export 'src/widgets/progress_checklist.dart';
export 'src/widgets/radio_mark.dart';
export 'src/widgets/section_card.dart';
export 'src/widgets/section_label.dart';
export 'src/widgets/settings_group.dart';
export 'src/widgets/sign_in_page.dart';
export 'src/widgets/sign_in_provider_buttons.dart';
export 'src/widgets/skeleton.dart';
export 'src/widgets/sparkline.dart';
export 'src/widgets/splash_screen.dart';
export 'src/widgets/stat_tile.dart';
export 'src/widgets/state_views.dart';
export 'src/widgets/step_progress.dart';
export 'src/widgets/stepper_field.dart';
export 'src/widgets/subscription_plans.dart';
export 'src/widgets/surface_card.dart';
export 'src/widgets/tap_band.dart';
export 'src/widgets/tip_banner.dart';
export 'src/widgets/trend_line.dart';
export 'src/widgets/trial_timeline.dart';
export 'src/widgets/unit_figure.dart';
export 'src/widgets/week_strip.dart';
