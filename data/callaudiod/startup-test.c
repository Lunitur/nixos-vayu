#define pa_context_set_default_sink test_set_default_sink
#define pa_context_set_sink_port_by_index test_set_sink_port
#define pa_context_get_card_info_by_index test_get_card
#define pa_context_set_card_profile_by_index test_set_profile
#define pa_context_set_source_mute_by_index test_set_source_mute
#define pa_operation_unref test_operation_unref
#include "cad-pulse.c"

static guint card_queries;
static pa_card_info_cb_t card_callback;
static const char *selected_profile;
static pa_context_success_cb_t profile_callback;
static void *profile_data;
static pa_context_success_cb_t mute_callback;
static void *mute_data;
static int requested_mute;
static int completed;

pa_operation *test_set_default_sink(pa_context *ctx, const char *name,
                                  pa_context_success_cb_t cb, void *data)
{
    return NULL;
}

pa_operation *test_set_sink_port(pa_context *ctx, uint32_t index, const char *port,
                               pa_context_success_cb_t cb, void *data)
{
    return NULL;
}

pa_operation *test_get_card(pa_context *ctx, uint32_t index,
                          pa_card_info_cb_t cb, void *data)
{
    card_queries++;
    g_assert_cmpuint(index, ==, 7);
    card_callback = cb;
    return NULL;
}

pa_operation *test_set_profile(pa_context *ctx, uint32_t index, const char *name,
                             pa_context_success_cb_t cb, void *data)
{
    selected_profile = name;
    profile_callback = cb;
    profile_data = data;
    return (pa_operation *)GINT_TO_POINTER(1);
}

pa_operation *test_set_source_mute(pa_context *ctx, uint32_t index, int mute,
                                 pa_context_success_cb_t cb, void *data)
{
    g_assert_cmpuint(index, ==, 2);
    requested_mute = mute;
    mute_callback = cb;
    mute_data = data;
    return (pa_operation *)GINT_TO_POINTER(1);
}

void test_operation_unref(pa_operation *op)
{
}

static void test_cardless_devices(void)
{
    CadPulse pulse = { .card_id = -1, .sink_id = -1, .source_id = -1 };
    pa_proplist *props = pa_proplist_new();
    pa_sink_info sink = { .index = 2, .card = PA_INVALID_INDEX, .proplist = props };
    pa_source_info source = { .index = 3, .card = PA_INVALID_INDEX,
        .monitor_of_sink = PA_INVALID_INDEX, .proplist = props };

    init_sink_info(NULL, &sink, 0, &pulse);
    init_source_info(NULL, &source, 0, &pulse);
    g_assert_cmpint(pulse.sink_id, ==, -1);
    g_assert_cmpint(pulse.source_id, ==, -1);
    pa_proplist_free(props);
}

static void test_missing_active_port(void)
{
    CadPulse pulse = { .card_id = 0, .sink_id = -1,
        .manager = G_OBJECT(cad_manager_get_default()),
        .audio_mode = CALL_AUDIO_MODE_UNKNOWN, .speaker_state = CALL_AUDIO_SPEAKER_UNKNOWN };
    pa_sink_port_info port = { .name = "Speaker", .type = PA_DEVICE_PORT_TYPE_SPEAKER };
    pa_sink_port_info *ports[] = { &port };
    pa_proplist *props = pa_proplist_new();
    pa_sink_info sink = { .index = 2, .card = 0, .name = "phone",
        .proplist = props, .n_ports = 1, .ports = ports, .active_port = NULL };

    init_sink_info(NULL, &sink, 0, &pulse);
    g_assert_cmpint(pulse.audio_mode, ==, CALL_AUDIO_MODE_DEFAULT);
    g_hash_table_destroy(pulse.sink_ports);
    g_free(pulse.speaker_port);
    g_free(pulse.sink_profile);
    pa_proplist_free(props);
}

static void test_late_card_change(void)
{
    CadPulse pulse = { .card_id = -1 };

    card_queries = 0;
    changed_cb(NULL, PA_SUBSCRIPTION_EVENT_CARD | PA_SUBSCRIPTION_EVENT_CHANGE, 7, &pulse);
    g_assert_cmpuint(card_queries, ==, 1);
    g_assert_true(card_callback == init_card_info);
}

static void command_complete(CadOperation *op)
{
    completed = op->success;
}

static void test_profiles(void)
{
    CadPulseOperation *missing_operation;
    pa_card_profile_info2 voice = { .name = "Voice Call (Earpiece, Mic)", .available = 1, .priority = 4500 };
    pa_card_profile_info2 hifi = { .name = "HiFi", .available = 1, .priority = 8400 };
    pa_card_profile_info2 off = { .name = "off" };
    pa_card_profile_info2 *profiles[] = { &voice, &hifi };
    pa_card_profile_info2 *initial[] = { &off, &hifi, &voice, NULL };
    CadPulse pulse = { .card_id = 7, .audio_mode = CALL_AUDIO_MODE_CALL,
        .sink_id = 1, .source_id = 2, .source_ready = TRUE,
        .sink_profile = "Voice Call: Earpiece: sink", .source_profile = "Voice Call: Mic: source" };
    pa_card_info card = { .index = 7, .n_profiles = 2, .profiles2 = profiles };

    for (guint i = 0; i < G_N_ELEMENTS(initial); i++) {
        CadPulseOperation *operation = g_new0(CadPulseOperation, 1);
        operation->pulse = &pulse;
        operation->value = CALL_AUDIO_MODE_CALL;
        operation->op = g_new0(CadOperation, 1);
        operation->op->type = CAD_OPERATION_SELECT_MODE;
        operation->op->callback = command_complete;
        card.active_profile2 = initial[i];
        selected_profile = NULL;
        completed = -1;

        set_card_profile(NULL, &card, 0, operation);
        if (initial[i] != &voice) {
            g_assert_cmpstr(selected_profile, ==, voice.name);
            g_assert_cmpint(completed, ==, -1);
            profile_callback(NULL, 1, profile_data);
        } else {
            g_assert_null(selected_profile);
        }
        g_assert_cmpint(completed, ==, 1);
    }

    missing_operation = g_new0(CadPulseOperation, 1);
    missing_operation->pulse = &pulse;
    missing_operation->value = CALL_AUDIO_MODE_CALL;
    missing_operation->op = g_new0(CadOperation, 1);
    missing_operation->op->callback = command_complete;
    card.active_profile2 = &off;
    card.n_profiles = 0;
    completed = -1;
    g_test_expect_message("callaudiod-pulse", G_LOG_LEVEL_WARNING, "No usable profile*");
    set_card_profile(NULL, &card, 0, missing_operation);
    g_test_assert_expected_messages();
    g_assert_cmpint(completed, ==, 0);
}

static void test_profile_devices(void)
{
    CadPulse pulse = { .sink_id = 1, .source_id = 2, .source_ready = TRUE,
        .sink_profile = "Voice Call: Earpiece: sink", .source_profile = "HiFi: Mic: source" };

    g_assert_false(profile_devices_ready(&pulse, CALL_AUDIO_MODE_CALL));
    pulse.source_profile = "Voice Call: Mic: source";
    g_assert_true(profile_devices_ready(&pulse, CALL_AUDIO_MODE_CALL));
    pulse.source_ready = FALSE;
    g_assert_false(profile_devices_ready(&pulse, CALL_AUDIO_MODE_CALL));
    pulse.source_ready = TRUE;
    g_assert_false(profile_devices_ready(&pulse, CALL_AUDIO_MODE_DEFAULT));
    pulse.source_id = -1;
    g_assert_false(profile_devices_ready(&pulse, CALL_AUDIO_MODE_CALL));
}

static void test_speaker_profiles(void)
{
    pa_card_profile_info2 earpiece = { .name = "Voice Call (Earpiece, Mic)", .available = 1, .priority = 4500 };
    pa_card_profile_info2 speaker = { .name = "Voice Call (Mic, Speaker)", .available = 1, .priority = 4300 };
    pa_card_profile_info2 hifi = { .name = "HiFi", .available = 1, .priority = 8400 };
    pa_card_profile_info2 *earpiece_profiles[] = { &earpiece };
    pa_card_profile_info2 *speaker_profiles[] = { &hifi, &speaker };
    pa_card_port_info ear = { .name = "[Out]Earpiece", .type = PA_DEVICE_PORT_TYPE_EARPIECE,
        .direction = PA_DIRECTION_OUTPUT, .priority = 300, .n_profiles = 1, .profiles2 = earpiece_profiles };
    pa_card_port_info spk = { .name = "[Out]Speaker", .type = PA_DEVICE_PORT_TYPE_SPEAKER,
        .direction = PA_DIRECTION_OUTPUT, .priority = 100, .n_profiles = 2, .profiles2 = speaker_profiles };
    pa_card_port_info *ports[] = { &ear, &spk };
    pa_card_info card = { .n_ports = 2, .ports = ports };
    const gchar *port = NULL;

    g_assert_true(speaker_profile(&card, TRUE, &port) == &speaker);
    g_assert_cmpstr(port, ==, spk.name);
    g_assert_true(speaker_profile(&card, FALSE, &port) == &earpiece);
    g_assert_cmpstr(port, ==, ear.name);
    speaker.available = 0;
    g_assert_null(speaker_profile(&card, TRUE, &port));
    ear.available = PA_PORT_AVAILABLE_NO;
    g_assert_null(speaker_profile(&card, FALSE, &port));
}

static void test_new_call_unmutes(void)
{
    CadPulse pulse = { .source_id = 2, .audio_mode = CALL_AUDIO_MODE_DEFAULT,
        .mic_state = CALL_AUDIO_MIC_OFF, .manager = G_OBJECT(cad_manager_get_default()) };
    CadPulseOperation *operation = g_new0(CadPulseOperation, 1);
    operation->pulse = &pulse;
    operation->value = CALL_AUDIO_MODE_CALL;
    operation->op = g_new0(CadOperation, 1);
    operation->op->type = CAD_OPERATION_SELECT_MODE;
    operation->op->callback = command_complete;
    requested_mute = -1;
    completed = -1;

    profile_switch_complete(NULL, 1, operation);
    g_assert_cmpint(requested_mute, ==, 0);
    g_assert_cmpint(completed, ==, -1);
    mute_callback(NULL, 1, mute_data);
    g_assert_cmpint(completed, ==, 1);
    g_assert_cmpint(pulse.mic_state, ==, CALL_AUDIO_MIC_ON);
    g_assert_cmpint(pulse.audio_mode, ==, CALL_AUDIO_MODE_CALL);
}

static void test_speaker_profile_fallback(void)
{
    CadPulse pulse = { .card_id = 7, .sink_id = 2, .has_voice_profile = TRUE,
        .audio_mode = CALL_AUDIO_MODE_CALL, .speaker_port = "[Out]Speaker" };
    pa_sink_port_info ear = { .name = "[Out]Earpiece" };
    pa_sink_port_info *ports[] = { &ear };
    pa_sink_info sink = { .index = 2, .card = 7, .active_port = &ear,
        .n_ports = 1, .ports = ports };
    CadPulseOperation *operation = g_new0(CadPulseOperation, 1);
    operation->pulse = &pulse;
    operation->value = TRUE;
    operation->op = g_new0(CadOperation, 1);
    operation->op->type = CAD_OPERATION_ENABLE_SPEAKER;
    operation->op->callback = command_complete;
    card_queries = 0;
    completed = -1;

    set_output_port(NULL, &sink, 0, operation);
    g_assert_cmpuint(card_queries, ==, 1);
    g_assert_true(card_callback == set_speaker_profile);
    g_assert_cmpint(completed, ==, 0);
}

int main(int argc, char **argv)
{
    g_test_init(&argc, &argv, NULL);
    g_test_add_func("/startup/cardless-devices", test_cardless_devices);
    g_test_add_func("/startup/missing-active-port", test_missing_active_port);
    g_test_add_func("/startup/late-card-change", test_late_card_change);
    g_test_add_func("/mode/profiles", test_profiles);
    g_test_add_func("/mode/devices-ready", test_profile_devices);
    g_test_add_func("/mode/new-call-unmutes", test_new_call_unmutes);
    g_test_add_func("/speaker/profiles", test_speaker_profiles);
    g_test_add_func("/speaker/profile-fallback", test_speaker_profile_fallback);
    return g_test_run();
}
