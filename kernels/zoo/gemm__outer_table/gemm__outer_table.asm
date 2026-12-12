{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set sample_ds = cr.full ~ ('.H' if out0_d2 <= 128 else '.L') %}
{% set smooth = act_out0 == 'hardswish' %}
{% macro mac(extra='') %}
    MULT.RC.VE LR0 LR7 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; LD.MULT R0 LR5 {{ cr.w }} {{ extra }} ;;
{% endmacro %}
{% macro store_rows(fn, tag) %}
{% if out0_d2 > 128 and out0_d2 % 128 %}
    BEQ LR14 {{ cr.height }}.L tail_{{ tag }} ;;
    ACTIVATE.QUANTIZE {{ fn }} {{ ds }} {{ oq }} {{ cr.out0 }} LR3 ; B stored ;;
tail_{{ tag }}:
{% endif %}
    ACTIVATE.QUANTIZE {{ fn }} {{ cr.full }}.H {{ oq }} {{ cr.out0 }} LR3 ; B stored ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR15 {{ cr.limits }}.H ;;
    SET LR8 CR0 ;;
    INC LR8 128 ;;
    ADD LR8 LR8 LR8 ;;
{% for i in range(7) %}
    ADD LR8 LR8 LR8 ;;
{% endfor %}
    ADD LR15 LR15 LR8 ;;
{% for i in range(5) %}
    {% if i %}INC LR0 1 ;{% endif %} LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
{% endfor %}
    SET LR0 CR0 ;;
{% if smooth %}
    SET LR1 CR0 ;;
    INC LR1 164 ;;
    ADD LR1 LR1 LR1 ;; {# Static signed e4, width eight: 0x148. #}
{% endif %}
batch:
    SET LR10 CR0 ; SET LR13 CR0 ;;
channel:
    SET LR4 LR2 ; SET LR9 CR0 ; SET LR14 CR0 ;;
spatial:
    ADD LR5 LR10 LR10 ;;
    ADD LR5 LR5 LR5 ;;
    LD.MULT R0 LR5 {{ cr.b }} ;;
{% for i in range(4) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD{{ '.FIRST' if i == 0 else '' }} ; INC LR5 1 {% if not loop.last %}; LD.MULT R0 LR5 {{ cr.b }}{% endif %} ;;
{% endfor %}
    SET LR6 LR13 ; SET LR11 LR4 ; SET LR12 CR0 ;;
    LD.MULT R0 LR6 {{ cr.w }} ; SET LR7 CR0 ; SET LR5 LR6 ;;
    LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR0 ; DEC LR7 1 ;;
tap:
    {{ mac('; INC LR7 1 ; INC LR5 1') }}
    {{ mac('; INC LR5 1') }}
    {{ mac('; INC LR5 1') }}
    {{ mac('; SET LR5 LR6 ; INC LR12 1 ; BEQ LR12 ' ~ cr.tap_count ~ '.L post') }}
{% if k > 128 %}
    ADD LR11 LR11 {{ cr.height }}.H ; LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR0 ;;
    BLT.S LR7 {{ cr.tap_count }}.H tap ;;
    INC LR6 4 ; LD.MULT R0 LR6 {{ cr.w }} ; SET LR7 CR0 ;;
    SET LR5 LR6 ;;
    DEC LR7 1 ; B tap ;;
{% else %}
    ADD LR11 LR11 {{ cr.height }}.H ; LD.MULT.CYCLIC LR11 {{ cr.in0 }} LR0 ; B tap ;;
{% endif %}
post:
    BEQ LR14 {{ cr.height }}.L next_width ;;
    INC LR4 1 ; B activate ;;
next_width:
    SET LR4 LR11 ;;
    INC LR4 1 ;;
activate:
{% if smooth %}
    LD.MULT R0 LR0 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ;;
    {% if out0_d2 == 1 and out0_d3 == 1 %}BLT.S {{ oq }} LR1 direct ;;{% endif %}
    SET LR7 CR0 ; SET LR8 CR0 ;;
    INC LR7 2 ; LD.MULT R0 LR7 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ACTIVATE.QUANTIZE generic {{ sample_ds }} {{ oq }} {{ cr.tmp }} LR8 ;;
    INC LR7 1 ; LD.MULT R0 LR7 {{ cr.guard }} ; SET LR11 CR0 ;;
    INC LR11 2 ;;
sample_table:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR8 1 ; ACTIVATE.QUANTIZE generic {{ sample_ds }} {{ oq }} {{ cr.tmp }} LR8 ; BLT.S LR8 LR11 sample_table ;;
    INC LR7 1 ; LD.MULT R0 LR7 {{ cr.guard }} ; SET LR8 CR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
sum_table:
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ; BLT.S LR8 LR11 sum_table ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.guard }} LR0 ;;
{% for i in range(3) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ;;
{% endfor %}
    {{ store_rows('identity', 'average') }}
direct:
{% elif act_out0 == 'hardsigmoid' %}
    SET LR7 CR1 ; SET LR8 CR0 ; LD.MULT R0 LR7 {{ cr.guard }} ;;
    INC LR8 127 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ iq }} {{ cr.tmp }} LR8 ;;
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.guard }} LR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ;;
{% endif %}
    {{ store_rows('generic', 'lookup') }}
stored:
    INC LR3 1 ; INC LR9 1 ;;
    INC LR14 1 ;;
    BLT.S LR14 {{ cr.height }}.H next_spatial ;;
    SET LR14 CR0 ;;
next_spatial:
    BLT.S LR9 {{ cr.plane }} spatial ;;
    SET LR13 LR6 ; INC LR10 1 ;;
    INC LR13 4 ; BLT.S LR10 {{ cr.limits }}.L channel ;;
    SET LR2 LR4 ; DEC LR15 1 ;;
    BNE LR15 CR0 batch ;;
    HALT ;;
