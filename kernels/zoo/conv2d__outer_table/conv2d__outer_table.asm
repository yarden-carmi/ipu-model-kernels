{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set ib = (in0_d1 + 127) // 128 %}
{% set ob = (out0_d1 + 127) // 128 %}
{% macro offset(reg, value) %}
{% for n in range(0, value | abs, 255) %}
    {{ 'INC' if value > 0 else 'DEC' }} {{ reg }} {{ [255, (value | abs) - n] | min }} ;;
{% endfor %}
{% endmacro %}
{% macro tap(k) %}
    BLT.S LR7 CR0 skip_{{k}} ;;
    BGE.S LR7 {{ cr.width }} skip_{{k}} ;;
{% for c in range(ib) %}
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR8 CR0 ;;
{% if c == ib-1 and cin % 128 and ib > 1 %}
    SET LR15 CR0 ;;
    {{ offset('LR15', cin % 128 - 1) }}
{% endif %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
channel_{{k}}_{{c}}:
    SET LR11 LR8 ; INC LR8 1 ; MULT.RC.VE LR14 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ; BLT.S LR8 {{ 'LR15' if c == ib-1 and cin % 128 and ib > 1 else cr.channel_end }} channel_{{k}}_{{c}} ;;
{% if not loop.last %}
    INC LR9 1 ;;
{% endif %}
{% endfor %}
    B tap_end_{{k}} ;;
skip_{{k}}:
    ADD LR5 LR5 {{ cr.tap_rows }}{% if ib > 1 %} ; INC LR9 {{ ib - 1 }}{% endif %} ;;
tap_end_{{k}}:
{% if k + 1 < kw %}
    INC LR7 1 ; INC LR9 1 ;;
{% endif %}
{% endmacro %}

    SET LR11 CR0 ;; DEC LR11 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR11 ; INC LR11 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR1 CR0 ;;
    DEC LR1 1 ;;
    SET LR2 CR0 ; SET LR3 CR0 ;;
    {{ offset('LR3', -padding) }}
    SET LR12 CR0 ;;
    {{ offset('LR12', -padding * ib) }}
pixel:
    SET LR5 CR0 ; SET LR10 CR0 ;;
block:
    SET LR14 CR0 ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ;;
    MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR14 ; INC LR5 1 ;;
    MULT.RC.VE LR14 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; SET LR7 LR3 ; SET LR9 LR12 ; INC LR5 1 ;;
{% for k in range(kw) %}{{ tap(k) }}{% endfor %}
    SET LR15 {{ cr.clamp }} ;;
    LD.MULT R1 LR15 {{ cr.weights }} ;;
    SET LR15 CR0 ;;
    INC LR15 128 ;;
    MULT.VE LR15 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.MAX ;;
{% if cout % 128 and ob > 1 %}
    BEQ LR10 {{ cr.block_end }} tail ;;
{% endif %}
{% if ob > 1 %}
    ACTIVATE.QUANTIZE generic {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR10 1 ; BLT.S LR10 {{ cr.block_end }} block ;;
{% else %}
    ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endif %}
{% if cout % 128 and ob > 1 %}
    B next_pixel ;;
tail:
    ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
next_pixel:
{% endif %}
    INC LR3 {{ stride }} ; INC LR12 {{ stride * ib }} ; INC LR2 1 ; BLT.S LR2 {{ cr.pixel_end }} pixel ;;
    HALT ;;
