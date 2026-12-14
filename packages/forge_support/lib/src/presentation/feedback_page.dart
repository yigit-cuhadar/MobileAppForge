import 'package:material_ui/material_ui.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:forge_core/forge_core.dart';
import 'package:forge_ui/forge_ui.dart';

import '../domain/feedback.dart';
import 'feedback_cubit.dart';
import 'feedback_strings.dart';

/// Help & feedback: a message, an email for the reply and Send. After
/// sending, a thanks and back. [source] says where it was opened and is
/// stored with the message.
class FeedbackPage extends StatelessWidget {
  const FeedbackPage({
    super.key,
    required this.source,
    this.strings = const FeedbackStrings(),
  });

  final String source;
  final FeedbackStrings strings;

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) => sl<FeedbackCubit>(param1: source),
    child: _FeedbackView(strings),
  );
}

class _FeedbackView extends StatefulWidget {
  const _FeedbackView(this.strings);

  final FeedbackStrings strings;

  @override
  State<_FeedbackView> createState() => _FeedbackViewState();
}

class _FeedbackViewState extends State<_FeedbackView> {
  late final FeedbackCubit _cubit = context.read<FeedbackCubit>();
  late final _message = TextEditingController(text: _cubit.state.draft.message);
  late final _email = TextEditingController(text: _cubit.state.draft.email);

  @override
  void dispose() {
    _message.dispose();
    _email.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    return BlocConsumer<FeedbackCubit, FeedbackState>(
      listenWhen: (previous, current) => previous.status != current.status,
      listener: (context, state) {
        switch (state.status) {
          case FeedbackFormStatus.sent:
            showForgeSnackbar(context, message: strings.sent);
            Navigator.of(context).pop();
          case FeedbackFormStatus.failed:
            showForgeSnackbar(
              context,
              message: state.failure is NetworkFailure
                  ? strings.offline
                  : strings.failed,
              error: true,
            );
          default:
        }
      },
      builder: (context, state) {
        final sending = state.status == FeedbackFormStatus.sending;
        final problems = state.problems;
        return Scaffold(
          appBar: ForgeAppBar(title: strings.title),
          body: PageBody(
            child: ListView(
              padding: const EdgeInsets.all(Gap.md),
              children: [
                ForgeTextField(
                  label: strings.message,
                  hint: strings.messageHint,
                  controller: _message,
                  multiline: true,
                  maxLength: FeedbackLimits.message,
                  enabled: !sending,
                  autofocus: true,
                  errorText: problems.contains(FeedbackProblem.emptyMessage)
                      ? strings.emptyMessage
                      : null,
                  onChanged: _cubit.setMessage,
                ),
                const SizedBox(height: Gap.md),
                ForgeTextField(
                  label: strings.email,
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const [AutofillHints.email],
                  maxLength: FeedbackLimits.email,
                  enabled: !sending,
                  textInputAction: TextInputAction.done,
                  errorText: problems.contains(FeedbackProblem.badEmail)
                      ? strings.badEmail
                      : null,
                  onChanged: _cubit.setEmail,
                ),
                const SizedBox(height: Gap.md),
                Text(
                  strings.note,
                  style: Theme.of(context).textTheme.bodySmall!
                      .copyWith(color: ForgeStyle.of(context).colors.inkMuted),
                ),
                const SizedBox(height: Gap.md),
                ForgeButton(
                  label: strings.send,
                  onPressed: sending ? null : _cubit.send,
                  loading: sending,
                  size: ForgeButtonSize.large,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
