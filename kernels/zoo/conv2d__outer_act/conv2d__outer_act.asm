{% set ic = (in0_d1 + 127) // 128 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set digits = 3 if stride == 2 else (2 if cin > 64 else 1) %}

{# One coefficient row stays resident for the whole horizontal sweep.
   Reduce each input pixel directly into its final output lane. #}
{% macro sweep(x, chunk, digit) %}
{% set begin = [0, (padding - x + stride - 1) // stride] | max %}
{% set end = [out0_d3, (in0_d3 + padding - x + stride - 1) // stride] | min %}
{% if begin < end %}
{% set offset = (begin * stride + x - padding) * ic + chunk %}
    SET LR8 LR5 ; SET LR9 CR0 ; SET LR10 CR0 ; LD.MULT R0 LR6 {{ cr.weights }} ;;
    {% if offset %}INC LR8 {{ offset }} ;{% endif %}
    {% if begin == 0 %}DEC LR9 1 ;{% elif begin > 1 %}INC LR9 {{ begin - 1 }} ;{% endif %}
    INC LR6 1 ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
{% if end - begin > 1 %}
    {% if end >= 4 %}INC LR10 {{ end - 3 }}{% elif end == 2 %}DEC LR10 1{% else %}SET LR10 CR0{% endif %} ;;
sweep_{{ x }}_{{ chunk }}_{{ digit }}:
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR9 {{ full }} ; INC LR9 1 ; INC LR8 {{ stride * ic }} ; LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ; BLT.S LR9 LR10 sweep_{{ x }}_{{ chunk }}_{{ digit }} ;;
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR9 {{ full }} ; INC LR9 1 ;;
{% else %}
    INC LR6 1 ;;
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR3 CR0 ;;
channel:
    SET LR4 CR0 ; SET LR7 CR0 ;;
{% for i in range(padding) %}
    SUB LR7 LR7 {{ cr.pitch }} ; DEC LR4 1 ;;
{% endfor %}
scanline:
    SET LR6 LR2 ; SET LR5 LR7 ; SET LR11 LR4 ; LD.MULT R0 LR2 {{ cr.weights }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.weights }} ; SET LR12 CR0 ;;
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; INC LR6 1 {% if kh > 1 %}; DEC LR12 {{ kh - 1 }}{% endif %} ;;
vertical:
    BLT.S LR11 CR0 skip_vertical ;;
    BGE.S LR11 {{ cr.height }} skip_vertical ;;
{% for x in range(kw) %}
{% for chunk in range(ic) %}
{% for digit in range(digits) %}
    {{ sweep(x, chunk, digit) }}
{% endfor %}
{% endfor %}
{% endfor %}
    B next_vertical ;;
skip_vertical:
    INC LR6 {{ kw * ic * digits }} ;;
next_vertical:
{% if kh > 1 %}
    INC LR11 1 ; ADD LR5 LR5 {{ cr.pitch }} ; INC LR12 1 ; BLT.S LR12 CR0 vertical ;;
{% endif %}
{% if stride == 2 %}ADD LR7 LR7 {{ cr.pitch }} ;;{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; ADD LR7 LR7 {{ cr.pitch }} ; INC LR4 {{ stride }} ; BLT.S LR4 {{ cr.yend }} scanline ;;
    ADD LR2 LR2 {{ cr.ciend }} ; INC LR3 1 ; BLT.S LR3 {{ cr.cend }} channel ;;
    HALT ;;
