{% set step = in0_d1 % in0_d2 %}
{% set neg = 2 * step >= in0_d2 %}
{% set q = in0_d1 // in0_d2 + (1 if neg else 0) %}
{% macro gather(i, last=false) %}
    MULT.EE LR4 CR1 0 LR8 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR0 {{ cr.scalar }}.L ; INC LR0 1 ; LD.MULT R1 LR6 {{ cr.in1 }} {% if step %}; ADD LR5 LR5 {{ cr.row_step }} ; {{ 'BLT.S' if neg else 'BGE.S' }} LR5 {{ cr.carry_limit }} carry_{{i}}{% endif %} ;;
sum_{{i}}:
    MULT.EE LR1 CR1 0 LR8 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR0 {{ cr.scalar }}.L ; ADD LR6 LR6 {{ cr.in1_blocks }} {% if q %}; INC LR4 {{q}}{% endif %} ; BGE.S LR4 LR9 wrap_{{i}} {% if last %}; INC LR7 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7{% else %}; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %} ;;
ready_{{i}}:
{% endmacro %}
{% macro cold(i, last=false) %}
{% if step %}
carry_{{i}}:
    {% if neg %}ADD LR5 LR5 {{ cr.rollover }} ; DEC LR4 1{% else %}SUB LR5 LR5 {{ cr.rollover }} ; INC LR4 1{% endif %} ; B sum_{{i}} ;;
{% endif %}
wrap_{{i}}:
    DEC LR4 128 ; INC LR5 1 {% if not last %}; LD.MULT R0 LR5 {{ cr.in0 }}{% endif %} ; B ready_{{i}} ;;
{% endmacro %}

// The in0 view maps (token, channel) to token + channel * in0_d1.
// Keep the quotient (lane) and remainder (row group) as separate counters.
// Each operand is read in its native format, with the other load pipelined.
    INC LR9 {{128-q}} ; INC LR10 128 ; DEC LR14 2 ;;
    INC LR1 128 ; INC LR13 119 ; DEC LR7 1 ;;
token:
    SET LR4 LR11 ; SET LR5 LR12 ; SET LR6 LR3 ;;
chunk:
    SET LR0 CR0 ; LD.MULT R0 LR5 {{ cr.in0 }} ;;
    DEC LR0 1 ;;
group:
{% for i in range(8) %}{{ gather(i) }}{% endfor %}
    BLT.S LR0 LR13 group ;;
{% for i in range(8,16) %}{{ gather(i, i == 15) }}{% endfor %}
{% if out0_d2 > 128 %}
    ADD LR0 LR3 LR15 ;;
    BLT.S LR6 LR0 chunk ;;
{% endif %}
    INC LR2 1 ; ADD LR12 LR12 {{ cr.blocks }} ; INC LR1 1 ;;
    ADD LR5 LR10 LR10 ; BLT.S LR12 {{ cr.rollover }} token_lane ;;
    SUB LR12 LR12 {{ cr.rollover }} ; INC LR11 1 ;;
token_lane:
    BLT.S LR1 LR5 token_next ;;
    SET LR1 LR10 ; INC LR3 1 ;;
token_next:
    BLT.S LR2 {{ cr.in0_d1 }} token ;;
{% if out0_d1 % 256 %}
pad:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.scalar }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; BLT.S LR7 LR14 pad ;;
{% endif %}
    HALT ;;

{% for i in range(16) %}{{ cold(i, i == 15) }}{% endfor %}
