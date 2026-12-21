// The blur of speed: the kernel WorldBlurEffect runs over each picture RealityKit has drawn.
// See "The look" in docs/cycling-app.md. The arithmetic is RatasKit's WorldBlur, which its tests
// hold to the canvas's, written again here for the graphics chip. It has not been built.

#include <metal_stdlib>
using namespace metal;

// The same as `BlurNumbers` in WorldBlurEffect.swift, field for field.
struct BlurNumbers {
    // From what the camera sees to the picture, and back.
    float4x4 projection;
    float4x4 unprojection;
    // Where the camera is in the world and how it is turned.
    float4x4 camera;
    // How far the world went while the shutter was open, as the camera sees it.
    float4 travel;
    // Where each rider is on the road, and 1 when there is one.
    float4 rider;
    float4 pacer;
    // The room a rider takes: to either side, from this height, to this height, ahead and behind.
    float4 room;
    // Under the room, where a tyre meets the road: how far along the rear and the front wheel
    // are from the rider, and how far to either side and ahead and behind each the foot of a tyre is.
    float4 tyres;
    float longest;
    float nearest;
    float vignette;
    // Nothing further off than this is smeared: the sky.
    float farthest;
    int32_t samples;
};

constexpr sampler betweenPixels(address::clamp_to_edge, filter::linear);
constexpr sampler atPixels(address::clamp_to_edge, filter::nearest);

// The point drawn at a place in the picture, as the camera sees it: x to the right, y up and z
// towards the viewer. Its w is 0 when that cannot be told, and for the sky, which is too far to smear.
static float4 seenAt(float2 place, float depth, constant BlurNumbers *numbers)
{
    float4 seen = numbers->unprojection * float4(place.x * 2 - 1, 1 - place.y * 2, depth, 1);
    if (!(abs(seen.w) > 1e-9)) {
        return float4(0);
    }
    float3 at = seen.xyz / seen.w;
    // What is drawn is in front of the camera, which is down its -z.
    if (!(at.z < 0) || !(length(at) <= numbers->farthest)) {
        return float4(0);
    }
    return float4(at, 1);
}

static bool inRoom(float3 seen, float4 rider, constant BlurNumbers *numbers)
{
    if (rider.w < 0.5) {
        return false;
    }
    float3 from = (numbers->camera * float4(seen, 1)).xyz - rider.xyz;
    float4 room = numbers->room;
    if (!(from.y <= room.z)) {
        return false;
    }
    if (from.y >= room.y) {
        return abs(from.x) <= room.x && abs(from.z) <= room.w;
    }
    // Under the room only the foot of each tyre is the rider's.
    float4 tyres = numbers->tyres;
    return abs(from.x) <= tyres.z && (abs(from.z - tyres.x) <= tyres.w || abs(from.z - tyres.y) <= tyres.w);
}

// Whether a point is of a rider, which stays sharp.
static bool isRider(float4 seen, constant BlurNumbers *numbers)
{
    return seen.w > 0.5 && (inRoom(seen.xyz, numbers->rider, numbers) || inRoom(seen.xyz, numbers->pacer, numbers));
}

[[kernel]]
void worldBlur(uint2 pixel [[thread_position_in_grid]],
               texture2d<half, access::sample> picture [[texture(0)]],
               texture2d<float, access::sample> depths [[texture(1)]],
               texture2d<half, access::write> shown [[texture(2)]],
               constant BlurNumbers *numbers [[buffer(0)]])
{
    // Whole groups of threads can reach beyond the picture.
    if (pixel.x >= shown.get_width() || pixel.y >= shown.get_height()) {
        return;
    }
    float2 size = float2(shown.get_width(), shown.get_height());
    float2 place = (float2(pixel) + 0.5) / size;
    half4 own = picture.sample(betweenPixels, place);

    float4 seen = seenAt(place, depths.sample(atPixels, place).r, numbers);
    if (isRider(seen, numbers)) {
        shown.write(own, pixel);
        return;
    }

    // The corners of the picture are darker at any speed.
    float2 fromMiddle = place - 0.5;
    float light = 1 - dot(fromMiddle, fromMiddle) * numbers->vignette;

    // From where the point is to where it is when the shutter closes.
    float2 smear = float2(0);
    if (seen.w > 0.5) {
        float3 moved = seen.xyz + numbers->travel.xyz;
        if (-moved.z > numbers->nearest) {
            float4 there = numbers->projection * float4(moved, 1);
            if (there.w > 1e-6) {
                smear = float2(there.x / there.w * 0.5 + 0.5, 0.5 - there.y / there.w * 0.5) - place;
                smear *= min(1.0, numbers->longest / max(length(smear), 1e-5));
            }
        }
    }
    // A point that goes less than half a pixel is shown as it is.
    if (!(length(smear * size) >= 0.5)) {
        shown.write(half4(half3(float3(own.rgb) * light), own.a), pixel);
        return;
    }

    // A number from 0 up to 1 for each pixel, so that no bands show.
    float jitter = fract(52.9829189 * fract(dot(float2(pixel) + 0.5, float2(0.06711056, 0.00583715))));
    float3 sum = float3(0);
    float count = 0;
    for (int index = 0; index < numbers->samples; index++) {
        float2 at = place + smear * ((float(index) + jitter) / float(numbers->samples) - 0.5);
        // A rider is not smeared into the world around it.
        if (isRider(seenAt(at, depths.sample(atPixels, at).r, numbers), numbers)) {
            continue;
        }
        sum += float3(picture.sample(betweenPixels, at).rgb);
        count += 1;
    }
    float3 colour = count > 0 ? sum / count : float3(own.rgb);
    shown.write(half4(half3(colour * light), own.a), pixel);
}
