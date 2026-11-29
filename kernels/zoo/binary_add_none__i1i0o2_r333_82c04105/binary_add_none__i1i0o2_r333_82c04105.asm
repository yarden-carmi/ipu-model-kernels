    INC LR10 128 ; DEC LR15 1 ; DEC LR1 1 ;;
token:
    SET LR4 LR11 ; SET LR5 LR12 ; SET LR13 LR3 ;;
    SET LR6 CR0 ;;
chunk:
    SET LR9 CR0 ;;
{% macro gather0_lane(i) %}
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.scalar }}.L ; ADD LR5 LR5 {{ cr.row_step }} ;;
{% if 2 * (in0_d1 % in0_d2) >= in0_d2 %}
    INC LR4 {{ in0_d1 // in0_d2 + 1 }} ; INC LR9 1 ; BGE.S LR5 CR0 lane0_{{ i }} ;;
    ADD LR5 LR5 {{ cr.rollover }} ; DEC LR4 1 ;;
{% else %}
    INC LR4 {{ in0_d1 // in0_d2 }} ; INC LR9 1 ; BLT.S LR5 {{ cr.rollover }} lane0_{{ i }} ;;
    SUB LR5 LR5 {{ cr.rollover }} ; INC LR4 1 ;;
{% endif %}
lane0_{{ i }}:
    BLT.S LR4 LR10 lane0_done_{{ i }} ;;
    DEC LR4 128 ; INC LR5 1 ;;
lane0_done_{{ i }}:
{% endmacro %}
gather0:
    // An output row always has 128 lanes. Check the loop bound once per
    // 16 lanes while retaining the strided view's per-lane carries.
{% for i in range(16) %}
{{ gather0_lane(i) }}
{% endfor %}
    BLT.S LR9 LR10 gather0 ;;
gather1_start:
    // The second input is channel-major, so a load one ahead can follow
    // a fixed row stride. Accumulate directly without requantizing either input.
    SET LR9 CR0 ; DEC LR10 3 ; LD.MULT R0 LR13 {{ cr.in1 }} ;;
    DEC LR9 1 ;;
gather1:
    MULT.EE LR8 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR9 {{ cr.scalar }}.L ; INC LR9 1 ; ADD LR13 LR13 LR7 ; LD.MULT R0 LR13 {{ cr.in1 }} ; BLT.S LR9 LR10 gather1 ;;
    MULT.EE LR8 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR9 {{ cr.scalar }}.L ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR9 1 ; ADD LR13 LR13 LR7 ;;
    INC LR6 1 ; INC LR10 3 ; BLT.S LR6 LR15 chunk ;;
    INC LR2 1 ; ADD LR12 LR12 {{ cr.blocks }} ; INC LR8 1 ;;
    BLT.S LR12 {{ cr.rollover }} token_lane ;;
    SUB LR12 LR12 {{ cr.rollover }} ; INC LR11 1 ;;
token_lane:
    BLT.S LR8 LR10 token_next ;;
    DEC LR8 128 ; INC LR3 1 ;;
token_next:
    BLT.S LR2 {{ cr.in0_d1 }} token ;;
    DEC LR14 1 ;;
    BGE.S LR1 LR14 finish ;;
    DEC LR14 1 ;;
pad:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.scalar }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; BLT.S LR1 LR14 pad ;;
finish:
    HALT ;;
// The strided view maps (token, channel) to the storage index
// token + channel * in0_d1. Walk its quotient and remainder by in0_d2.
