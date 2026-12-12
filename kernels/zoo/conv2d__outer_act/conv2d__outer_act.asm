{% set ic = (in0_d1 + 127) // 128 %}
{% set oc = (out0_d1 + 127) // 128 %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}

{% macro adjust(reg, amount) %}
{% for i in range(0, amount | abs, 255) %}
    {{ 'INC' if amount > 0 else 'DEC' }} {{ reg }} {{ [255, (amount | abs) - i] | min }} ;;
{% endfor %}
{% endmacro %}

{# Each pixel row stays in R0 while the coefficient vectors stream past it.
   LR6 points one row behind the next load. LR8 selects the input channel. #}
{% macro tap(x) %}
    SET LR15 LR3 ; SET LR7 LR11 ;;
{% if x %}
    INC LR15 {{ x }} ; INC LR7 {{ x * ic }} ;;
{% endif %}
    BLT.S LR15 CR0 skip_{{ x }} ;;
    BGE.S LR15 {{ cr.width }} skip_{{ x }} ;;
{% for chunk in range(ic) %}
    SET LR8 CR0 ; SET LR9 CR0 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.weights }} LR0 ; INC LR6 1 ; DEC LR8 1{% if cin - chunk * 128 > 1 %} ; INC LR9 {{ [128, cin - chunk * 128] | min - 1 }}{% endif %} ;;
dot_{{ x }}_{{ chunk }}:
    MULT.RC.VE LR0 LR8 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.weights }} LR0 ; INC LR6 1 ; INC LR8 1 ;;
    MULT.RC.VE LR0 LR8 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; LD.MULT.CYCLIC LR6 {{ cr.weights }} LR0 ; INC LR6 1 ; BLT.S LR8 LR9 dot_{{ x }}_{{ chunk }} ;;
    DEC LR6 1{% if not loop.last %} ; INC LR7 1{% endif %} ;;
{% endfor %}
    B next_{{ x }} ;;
skip_{{ x }}:
    {{ adjust('LR6', 2 * cin) }}
next_{{ x }}:
{% endmacro %}

    SET LR0 CR0 ; SET LR12 CR0 ; SET LR13 CR0 ;;
channel_block:
    SET LR1 LR13 ; SET LR2 CR0 ; SET LR4 CR0 ;;
    DEC LR1 {{ oc }}{% if padding %} ; DEC LR2 {{ padding }}{% endif %} ;;
    {{ adjust('LR4', -padding * (in0_d3 + 1) * ic) }}
output_y:
    SET LR3 CR0 ; SET LR5 LR4 ;;
{% if padding %}
    DEC LR3 {{ padding }} ;;
{% endif %}
output_x:
    SET LR6 LR12 ; SET LR10 LR2 ; SET LR11 LR5 ; LD.MULT.CYCLIC LR12 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR6 {{ cr.weights }} LR0 ; INC LR6 1 ; SET LR14 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if kh > 1 %} ; DEC LR14 {{ kh - 1 }}{% endif %} ;;
tap_y:
    BLT.S LR10 CR0 skip_y ;;
    BGE.S LR10 {{ cr.height }} skip_y ;;
{% for x in range(kw) %}{{ tap(x) }}{% endfor %}
    B next_y ;;
skip_y:
    {{ adjust('LR6', 2 * cin * kw) }}
next_y:
    INC LR10 1 ; ADD LR11 LR11 {{ cr.pitch }}{% if kh > 1 %} ; INC LR14 1 ; BLT.S LR14 CR0 tap_y{% endif %} ;;
{% if oc > 1 %}
    SET LR15 CR0 ;;
    INC LR15 {{ oc - 1 }} ;;
    BEQ LR13 LR15 store_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 {{ oc }} ; B advance_x ;;
store_tail:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 {{ oc }} ;;
advance_x:
    INC LR5 {{ stride * ic }} ; INC LR3 {{ stride }} ; BLT.S LR3 {{ cr.xend }} output_x ;;
{% if stride == 2 %}
    ADD LR4 LR4 {{ cr.pitch }} ;;
{% endif %}
    ADD LR4 LR4 {{ cr.pitch }} ; INC LR2 {{ stride }} ; BLT.S LR2 {{ cr.yend }} output_y ;;
{% if oc > 1 %}
    ADD LR12 LR12 {{ cr.ciend }} ; INC LR13 1 ; BLT.S LR13 LR15 channel_block ;;
{% endif %}
    HALT ;;
