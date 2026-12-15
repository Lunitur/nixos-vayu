#include <algorithm>
#include <array>
#include <cassert>
#include <cmath>
#include <memory>
#include <string>
#include <sys/mman.h>
#include <unistd.h>
#include <linux/v4l2-controls.h>

#include <libcamera/camera_manager.h>
#include <libcamera/control_ids.h>
#include <libcamera/formats.h>
#include <libcamera/stream.h>
#include <libcamera/internal/software_isp/swstats_cpu.h>
#include <libcamera/ipa/softisp_ipa_interface.h>

using namespace libcamera;

static SharedFD buffer()
{
	SharedFD fd(memfd_create("camera-test", MFD_CLOEXEC));
	assert(fd.isValid() && ftruncate(fd.get(), getpagesize()) == 0);
	return fd;
}

// A repeating RAW10 group with a black pedestal of 16 in the upper 8 bits.
struct Colour {
	uint8_t r, g, b;
};

static void scene(SwStatsCpu &stats, unsigned int frame, Colour subject,
		  Colour patch, unsigned int patchWidth, int texture = 0)
{
	uint8_t even[400], odd[400];
	for (unsigned int x = 0; x < 320; x += 4) {
		auto [r, g, b] = x < patchWidth ? patch : subject;
		if (x >= 128 && x < 192)
			g += (x & 4) ? texture : -texture;
		const unsigned int i = x * 5 / 4;
		even[i] = even[i + 2] = b;
		even[i + 1] = even[i + 3] = odd[i] = odd[i + 2] = g;
		odd[i + 1] = odd[i + 3] = r;
		even[i + 4] = odd[i + 4] = 0;
	}
	const uint8_t *lines[] = { nullptr, even, odd };
	stats.startFrame(frame);
	for (unsigned int y = 0; y < 240; y += 2)
		stats.processLine0(frame, y, lines, y / 120);
	stats.finishFrame(frame, 0);
}

static void checkSensor(const std::string &dir, const std::string &model,
			int gainMin, int gainMax, bool autofocus)
{
	const Control<int32_t> exposure(V4L2_CID_EXPOSURE, "Exposure", "v4l2", ControlId::Direction::In);
	const Control<int32_t> gain(V4L2_CID_ANALOGUE_GAIN, "Gain", "v4l2", ControlId::Direction::In);
	const Control<int32_t> blank(V4L2_CID_VBLANK, "VBlank", "v4l2", ControlId::Direction::In);
	const ControlIdMap ids{{ exposure.id(), &exposure }, { gain.id(), &gain }, { blank.id(), &blank }};
	const ControlInfoMap sensor({
		{ &blank, ControlInfo(10, 4000, 1760) },
		{ &exposure, ControlInfo(4, 2000, 100) },
		{ &gain, ControlInfo(gainMin, gainMax, gainMin) },
	}, ids);

	CameraManager manager;
	SwStatsCpu stats(manager);
	StreamConfiguration config;
	config.pixelFormat = formats::SBGGR10_CSI2P;
	config.size = { 320, 240 };
	config.stride = 400;
	assert(stats.configure(config, 2) == 0);
	stats.setWindow(Rectangle(config.size));

	std::unique_ptr<ipa::softisp::IPASoftIspInterface> ipa(
		static_cast<ipa::softisp::IPASoftIspInterface *>(ipaCreate()));
	IPACameraSensorInfo info{};
	info.outputSize = config.size;
	info.minLineLength = 4000;
	info.pixelRate = 240000000;
	ControlInfoMap ipaControls;
	bool ccm = false, lsc = false;
	assert(ipa->init({ dir + "/" + model + ".yaml", model }, stats.getStatsFD(), buffer(),
			 info, sensor, &ipaControls, &ccm, &lsc) == 0);
	assert(ccm && !lsc);
	assert(ipa->configure({ sensor, 0, autofocus ? 1023 : 0 }, &ipaControls) == 0);
	assert(ipaControls.count(&controls::AfTrigger) == autofocus);
	assert(ipaControls.count(&controls::LensPosition) == autofocus);
	assert(ipa->start() == 0);

	int temperature = 0;
	std::array<float, 2> gains{};
	int lens = 0, moves = 0;
	bool updated = false, unityGain = false;
	ipa->metadataReady.connect(&unityGain, [&](uint32_t, const ControlList &metadata) {
		temperature = metadata.get(controls::ColourTemperature).value_or(0);
		if (auto colour = metadata.get(controls::ColourGains))
			gains = { (*colour)[0], (*colour)[1] };
		unityGain = metadata.get(controls::AnalogueGain) == 1.0f;
	});
	ipa->setFocusPosition.connect(&lens, [&](int32_t position) {
		assert(autofocus && position >= 0 && position <= 1023);
		assert(std::abs(position - lens) <= 82);
		lens = position;
		++moves;
	});
	ipa->setSensorControls.connect(&updated, [&](const ControlList &values) {
		updated = values.get(gain) == gainMin && values.get(exposure) == 100;
	});

	// Without valid statistics the first frame must retain the sensor values.
	ControlList values(sensor);
	values.set(exposure, 100);
	values.set(gain, gainMin);
	ControlList request(ipaControls);
	auto process = [&](unsigned int frame) {
		ipa->queueRequest(frame, request);
		request.clear();
		ipa->computeParams(frame);
		ipa->processStats(frame, 0, values);
	};
	process(0);
	assert(updated && unityGain && !moves);
	for (unsigned int i = 1; i < SwStatsCpu::kStatPerNumFrames; ++i)
		process(i);

	if (model != "s5k3t2") {
		const Colour blue{ 28, 80, 196 }, orange{ 185, 90, 30 };
		const bool main = model == "imx582";
		const Colour daylight = main ? Colour{ 61, 116, 83 } : Colour{ 59, 116, 100 };
		const Colour tungsten = main ? Colour{ 103, 116, 49 } : Colour{ 94, 116, 64 };
		const auto initial = gains;
		assert(std::abs(initial[0] - (main ? 1.786f : 1.927f)) < 0.01f);
		assert(std::abs(initial[1] - (main ? 1.890f : 1.441f)) < 0.01f);
		unsigned int frame = SwStatsCpu::kStatPerNumFrames;
		auto show = [&](Colour subject, Colour patch = {}, unsigned int width = 0, int texture = 0) {
			scene(stats, frame, subject, patch, width, texture);
			process(frame++);
			while (frame % SwStatsCpu::kStatPerNumFrames) {
				stats.finishFrame(frame, 0);
				process(frame++);
			}
		};

		for (Colour subject : { blue, orange, Colour{ 17, 18, 17 }, Colour{ 255, 255, 255 } }) {
			show(subject);
			assert(temperature == 5000 && gains == initial);
		}

		// A neutral patch should drive gradual adaptation even on a coloured background.
		show(orange, daylight, 80);
		assert(temperature > 5000 && temperature < 5500);
		for (int i = 0; i < 24; ++i)
			show(orange, daylight, 80);
		assert(temperature > 6400 && gains[0] > initial[0] && gains[1] < initial[1]);
		const auto settled = gains;
		show(blue);
		assert(gains == settled);
		for (int i = 0; i < 24; ++i)
			show(blue, tungsten, 80);
		assert(temperature < 2950 && gains[0] < initial[0] && gains[1] > initial[1]);
		assert(std::abs(gains[0] * (tungsten.r - 16) - 100) < 3);
		assert(std::abs(gains[1] * (tungsten.b - 16) - 100) < 3);

		if (autofocus) {
			auto focus = [&](int contrast) { show(daylight, {}, 0, contrast); };
			auto track = [&](int target) {
				for (int i = 0; i < 36; ++i)
					focus(std::max(2, 48 - std::abs(lens - target) / 5));
				assert(std::abs(lens - target) <= 11);
			};

			request.set(controls::AfTrigger, controls::AfTriggerStart);
			track(430);
			const int locked = moves;
			for (int i = 0; i < 6; ++i)
				focus(70);
			focus(3);
			focus(3);
			assert(moves == locked);
			focus(48);
			assert(moves == locked);
			track(736);

			request.set(controls::LensPosition, 25.0f);
			for (int i = 0; i < 10; ++i)
				focus(5);
			assert(lens == 256);
			request.set(controls::AfTrigger, controls::AfTriggerStart);
			focus(5);
			assert(lens < 256);
			request.set(controls::AfTrigger, controls::AfTriggerCancel);
			const int stopped = moves;
			for (int i = 0; i < 6; ++i)
				focus(48);
			assert(moves == stopped);
		}
	}
	ipa->stop();
}

int main(int argc, char **argv)
{
	assert(argc == 2);
	for (Size max : { Size(2584, 1940), Size(3272, 2464), Size(7992, 6000), Size(1920, 1080) }) {
		StreamFormats streams({ { formats::RGB888, { SizeRange({ 4, 2 }, max, 4, 2) } } });
		auto sizes = streams.sizes(formats::RGB888);
		assert(std::count(sizes.begin(), sizes.end(), max) == 1);
		assert(sizes.back() == max);
	}
	checkSensor(argv[1], "s5k3t2", 32, 512, false);
	checkSensor(argv[1], "ov8856", 128, 2047, false);
	checkSensor(argv[1], "imx582", 0, 978, true);
}
