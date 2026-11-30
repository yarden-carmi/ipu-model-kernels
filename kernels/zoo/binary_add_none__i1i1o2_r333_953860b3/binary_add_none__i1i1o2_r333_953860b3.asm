// in0's view maps (token, channel) to token + channel * in0_d1.
// LR4 is the quotient's lane, LR5 the remainder's row plus its block.
{% set negative = 2 * (in0_d1 % in0_d2) >= in0_d2 %}
{% set step = in0_d1 // in0_d2 + (1 if negative else 0) %}
    INC LR10 128 ; DEC LR7 1 ; INC LR3 {{ 128 - step }} ;;
token:
    SET LR4 LR11 ; SET LR5 LR12 ; SET LR8 LR1 ;;
    SET LR6 CR0 ;;
chunk:
    DEC LR9 1 ;;
gather0:
    LD.MULT R0 LR5 {{ cr.in0 }} ;;
{% macro gather0_lane(i, preload) %}
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.scalar }}.L ; INC LR9 1 ; ADD LR5 LR5 {{ cr.row_step }} ;
{% if negative %}
    BGE.S LR5 {{ cr.carry_at }} row_ready_{{ i }} ;;
    ADD LR5 LR5 {{ cr.rollover }} ; DEC LR4 1 ;;
{% else %}
    BLT.S LR5 {{ cr.carry_at }} row_ready_{{ i }} ;;
    SUB LR5 LR5 {{ cr.rollover }} ; INC LR4 1 ;;
{% endif %}
row_ready_{{ i }}:
    {% if step %}INC LR4 {{ step }} ;{% endif %} {% if preload %}LD.MULT R0 LR5 {{ cr.in0 }} ;{% endif %} BLT.S LR4 LR3 lane_ready_{{ i }} ;;
    DEC LR4 128 ; INC LR5 1 ; {% if preload %}LD.MULT R0 LR5 {{ cr.in0 }} ;{% endif %} ;;
lane_ready_{{ i }}:
{% endmacro %}
{% for i in range(16) %}
    {{ gather0_lane(i, i != 15) }}
{% endfor %}
    INC LR9 1 ;;
    BLT.S LR9 LR10 gather0_next ;;
    B gather1_setup ;;
gather0_next:
    DEC LR9 1 ; B gather0 ;;
gather1_setup:
    SET LR9 CR0 ; INC LR7 1 ;;
    DEC LR9 1 ;;
// in1 already has tokens on its lanes. Keep the token lane fixed and
// pipeline consecutive channel rows into the additions, without scratch.
gather1:
    LD.MULT R0 LR8 {{ cr.in1 }} ;;
{% macro gather1_lane(preload) %}
    MULT.EE LR13 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR9 {{ cr.scalar }}.L ; INC LR9 1 ; ADD LR8 LR8 {{ cr.in1_blocks }} ;
    {% if preload %}LD.MULT R0 LR8 {{ cr.in1 }} ;{% endif %} ;;
{% endmacro %}
{% for i in range(16) %}
    {{ gather1_lane(i != 15) }}
{% endfor %}
    INC LR9 1 ;;
    BLT.S LR9 LR10 gather1_next ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR6 1 ;;
    SET LR9 CR0 ; BLT.S LR6 LR15 chunk ;;
    INC LR2 1 ; ADD LR12 LR12 {{ cr.blocks }} ; INC LR13 1 ;;
    BLT.S LR12 {{ cr.rollover }} token_lane ;;
    SUB LR12 LR12 {{ cr.rollover }} ; INC LR11 1 ;;
token_lane:
    BLT.S LR13 LR10 token_next ;;
    SET LR13 CR0 ; INC LR1 1 ;;
token_next:
    BLT.S LR2 {{ cr.in0_d1 }} token ;;
{% if out0_d1 % 256 %}
    DEC LR14 1 ;;
pad:
    INC LR7 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.scalar }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    BLT.S LR7 LR14 pad ;;
{% endif %}
    HALT ;;
gather1_next:
    DEC LR9 1 ; B gather1 ;;
