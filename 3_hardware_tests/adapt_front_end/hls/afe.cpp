#include "afe.h"

// ---------------- unchanged from 5-preprocess.cpp (adapt_fpga, branch computing-frontiers-2024)
void ped_subtract(const uint8_t bank,
                  const uint8_t starting_sample_number,
                  hls::stream<vec_uint16_16> & packet_samples,
                  const vec_uint16_16 * peds,
                  hls::stream<vec_int32_16> & ped_sub_results) {

    ped_samples: for (uint16_t s = 0; s < NUM_SAMPLES; ++s) {

        vec_uint16_16 svec = packet_samples.read();

        // calculate base address for integral
        const uint16_t idx = (starting_sample_number + s) % NUM_SAMPLES;
        vec_uint16_16 pvec = peds[bank * NUM_SAMPLES + idx];

        vec_int32_16 rvec;

        ped_channel: for (uint8_t c = 0; c < NUM_CHANNELS; ++c) {
            uint16_t s = svec[c];
            uint16_t p = pvec[c];
            int32_t r = (int32_t) s - (int32_t) p;
            rvec[c] = r;
        }
        ped_sub_results << rvec;
    }
}

void integrate(const int16_t base_addr,
              hls::stream<vec_int32_16> & ped_sub_results,
              const int16_t *bounds,
              hls::stream<vec_int32_16> & integrals) {

    vec_int32_16 prefix_sums[NUM_SAMPLES+1];
    vec_int32_16 current = 0;
    vec_int32_16 tmp;

    prefix_sums[0] = 0;

    int_samples: for (uint16_t s = 0; s < NUM_SAMPLES; ++s) {

        tmp = ped_sub_results.read();
        current += tmp;
        prefix_sums[s+1] = current;

    }

    int_integrals: for (uint8_t i = 0; i < NUM_INTEGRALS; ++i) {
        int16_t start = bounds[2*i] + base_addr;
        start = (start < 0) ? start + NUM_SAMPLES : start;
        int16_t end = bounds[2*i+1] + base_addr;
        end = (end>=NUM_SAMPLES) ? end - NUM_SAMPLES : end;
        vec_int32_16 integral = (end<start) ?
            prefix_sums[NUM_SAMPLES] - prefix_sums[start] + prefix_sums[end+1] :
            prefix_sums[end+1]-prefix_sums[start];
        integrals << integral;
    }
}

void zero_suppress(hls::stream<vec_int32_16> & integrals,
                   const int32_t * zero_thresholds,
                   hls::stream<vec_int32_16> & zeroed_integrals) {

    vec_int32_16 integral;

    zero_integrals: for(uint8_t i = 0; i < NUM_INTEGRALS; ++i) {
        integral = integrals.read();
        const int32_t threshold = zero_thresholds[i];
        vec_int32_16 zeroed_integral;

        zero_channels: for(uint8_t c = 0; c < NUM_CHANNELS; ++c) {
            zeroed_integral[c] = (integral[c] < threshold) ? 0 : integral[c];
        }

        zeroed_integrals << zeroed_integral;
    }
}
// ---------------- end of unchanged code

// Wrapper: replaces read_params + read_samples (m_axi) with a stream reader.
static void read_packet(hls::stream<vec_uint16_16> &pkt_in,
                        hls::stream<uint8_t> &bank_s, hls::stream<uint8_t> &ssn_s,
                        hls::stream<int16_t> &base_s,
                        hls::stream<vec_uint16_16> &packet_samples) {
    vec_uint16_16 h = pkt_in.read();
    uint8_t bank = h[0], ssn = h[1], fine = h[2];
    int16_t base_addr = fine - ssn;                       // as read_params()
    base_addr = (base_addr < 0) ? base_addr + NUM_SAMPLES : base_addr;
    bank_s << bank; ssn_s << ssn; base_s << base_addr;
    read_samples_loop: for (int i = 0; i < NUM_SAMPLES; i++) packet_samples << pkt_in.read();
}

static void ped_stage(hls::stream<uint8_t> &bank_s, hls::stream<uint8_t> &ssn_s,
                      hls::stream<vec_uint16_16> &packet_samples, const vec_uint16_16 *peds,
                      hls::stream<vec_int32_16> &ped_sub_results) {
    uint8_t bank = bank_s.read(), ssn = ssn_s.read();
    ped_subtract(bank, ssn, packet_samples, peds, ped_sub_results);
}

static void int_stage(hls::stream<int16_t> &base_s, hls::stream<vec_int32_16> &ped_sub_results,
                      const int16_t *bounds, hls::stream<vec_int32_16> &integrals) {
    integrate(base_s.read(), ped_sub_results, bounds, integrals);
}

void afe(hls::stream<vec_uint16_16> &pkt_in,
         const vec_uint16_16 peds[2 * NUM_SAMPLES],
         const int16_t bounds[2 * NUM_INTEGRALS],
         const int32_t zero_thresholds[NUM_INTEGRALS],
         hls::stream<vec_int32_16> &integ_out) {
#pragma HLS INTERFACE mode=axis port=pkt_in
#pragma HLS INTERFACE mode=axis port=integ_out
#pragma HLS INTERFACE mode=ap_memory port=peds
#pragma HLS INTERFACE mode=ap_memory port=bounds
#pragma HLS INTERFACE mode=ap_memory port=zero_thresholds

    hls::stream<uint8_t> bank_s, ssn_s;
    hls::stream<int16_t> base_s;
    hls::stream<vec_uint16_16> packet_samples;
    hls::stream<vec_int32_16> ped_sub_results;
    hls::stream<vec_int32_16> integrals;
    // same FIFO depths as dataflow_alpha() in the original
#pragma HLS STREAM variable=packet_samples depth=256
#pragma HLS STREAM variable=ped_sub_results depth=256
#pragma HLS STREAM variable=integrals depth=4
#pragma HLS DATAFLOW

    read_packet(pkt_in, bank_s, ssn_s, base_s, packet_samples);
    ped_stage(bank_s, ssn_s, packet_samples, peds, ped_sub_results);
    int_stage(base_s, ped_sub_results, bounds, integrals);
    zero_suppress(integrals, zero_thresholds, integ_out);
}
