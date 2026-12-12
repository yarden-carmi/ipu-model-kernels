{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set chunks = (k+127)//128 %}
{% set parts = 4 %}
{% set tiles = cr.tile_limits %}
{% set smooth = act_out0 == 'hardswish' %}
{% set output = cr.out0 %}
{% set paired = in0_d3 > 1 %}
{% macro mac(extra='') %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 {{ extra }} ;;
{% endmacro %}
{% macro phase(p) %}
    SET LR11 LR2 ; SET LR7 CR0 ; SET LR8 CR0 ;;
{% if p %}
{% if k // 128 %}
    INC LR11 {{ k // 128 }} ;;
{% endif %}
{% if k % 128 %}
    INC LR8 {{ k % 128 }} ;;
{% endif %}
{% if k <= 64 %}
    INC LR12 {{ k }} ;;
{% endif %}
{% endif %}
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
tap_{{ p }}:
{% for part in range(parts-1) %}
    {{ mac() }}
{% endfor %}
{% if chunks == 1 and (not p or k <= 64) %}
    {{ mac('; INC LR8 1 ; BLT.S LR8 LR12 tap_' ~ p) }}
{% else %}
    {{ mac('; INC LR7 1 ; INC.MODP2 LR8 CR1 7') }}
    BEQ LR7 {{ cr.tap_count }}.L end_{{ p }} ;;
    BNE LR8 CR0 tap_{{ p }} ;;
    INC LR11 1 ; LD.MULT R0 LR11 {{ cr.in0 }} ; B tap_{{ p }} ;;
end_{{ p }}:
{% endif %}
{% if p and k <= 64 %}
    DEC LR12 {{ k }} ;;
{% endif %}
{% endmacro %}
{% macro store_rows(fn, tag) %}
{% if paired and in0_d3 % 2 %}
    BEQ LR14 LR13 odd_{{ tag }} ;;
{% endif %}
    BEQ LR9 {{ tiles }}.L tail_{{ tag }} ;;
full_{{ tag }}:
    ACTIVATE.QUANTIZE {{ fn }} {{ ds }} {{ oq }} {{ output }} LR3 ; B stored ;;
tail_{{ tag }}:
    ACTIVATE.QUANTIZE {{ fn }} {{ cr.tail }}.L {{ oq }} {{ output }} LR3 ; B stored ;;
{% if paired and in0_d3 % 2 %}
odd_{{ tag }}:
    BLT.S LR9 {{ tiles }}.H full_{{ tag }} ;;
    BEQ LR9 {{ tiles }}.H odd_tail_{{ tag }} ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.H {{ oq }} {{ output }} LR3 ; B stored ;;
odd_tail_{{ tag }}:
    ACTIVATE.QUANTIZE {{ fn }} {{ cr.tail }}.H {{ oq }} {{ output }} LR3 ; B stored ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
{% for i in range(5) %}
    {% if i %}INC LR0 1 ;{% endif %} LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR14 CR0 ;;
{% if smooth %}
    SET LR1 CR0 ;;
    INC LR1 164 ;;
    ADD LR1 LR1 LR1 ;; {# Static signed e4, width eight: 0x148. #}
{% endif %}
{% if chunks == 1 %}
    SET LR12 {{ cr.tap_count }}.L ;;
    DEC LR12 1 ;;
{% endif %}
group:
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR9 CR0 ;;
    INC LR14 1 ;;
tile:
    LD.MULT R0 LR5 {{ cr.b }} ;;
{% for i in range(parts) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD{{ '.FIRST' if i == 0 else '' }} ; INC LR5 1 {% if not loop.last %}; LD.MULT R0 LR5 {{ cr.b }}{% endif %} ;;
{% endfor %}
    LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 {% if paired %}; BGE.S LR9 {{ tiles }}.H skip_first{% endif %} ;;
    {{ phase(0) }}
{% if paired %}
{% if n//128 %}
    BGE.S LR9 LR15 second ;;
    ADD LR6 LR6 {{ cr.tap_count }}.H ; B post ;;
{% endif %}
    B second ;;
skip_first:
    ADD LR6 LR6 {{ cr.tap_count }}.H ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ;;
second:
{% if in0_d3 % 2 %}
    BEQ LR14 LR13 skip_second ;;
{% endif %}
    {{ phase(1) }}
    B post ;;
{% if in0_d3 % 2 %}
skip_second:
    ADD LR6 LR6 {{ cr.tap_count }}.H ;;
{% endif %}
post:
{% endif %}
{% if act_out0 == 'hardswish' %}
    LD.MULT R0 LR0 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ;;
{% if smooth %}
    {# Signed formats with fewer than four exponent bits tolerate a single lookup. #}
    INC LR9 1 ;;
    BLT.S {{ oq }} LR1 direct ;;
    SET LR7 CR0 ; SET LR8 CR0 ;;
    INC LR7 2 ; LD.MULT R0 LR7 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR8 ;;
    INC LR7 1 ; LD.MULT R0 LR7 {{ cr.guard }} ; SET LR11 CR0 ;;
    INC LR11 126 ;;
sample_table:
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR8 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR8 ; BLT.S LR8 LR11 sample_table ;;
    INC LR7 1 ; LD.MULT R0 LR7 {{ cr.guard }} ; SET LR8 CR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD.FIRST ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
sum_table:
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ; BLT.S LR8 LR11 sum_table ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD ;;
    {{ store_rows('identity', 'average') }}
direct:
{% endif %}
{% elif act_out0 == 'hardsigmoid' %}
    SET LR7 CR1 ; SET LR8 CR0 ; LD.MULT R0 LR7 {{ cr.guard }} ;;
    INC LR8 127 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ iq }} {{ cr.tmp }} LR8 ;;
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.guard }} LR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ;;
{% endif %}
{% if not smooth %}
    INC LR9 1 ;;
{% endif %}
    {{ store_rows('generic', 'lookup') }}
stored:
    INC LR3 1 ; BLT.S LR9 {{ tiles }}.L tile ;;
{% if in0_d3 % 2 %}
    BNE LR14 LR13 pair ;;
    SET LR14 CR0 ; INC LR2 {{ ((2*k+127)//128) }} ; B next ;;
pair:
{% endif %}
    INC LR2 {{ ((2*k+127)//128) }} ;;
{% if in0_d3 % 2 %}
next:
{% endif %}
{% if not in0_d3 % 2 %}
    BNE LR14 LR13 advance ;;
reset:
    SET LR14 CR0 ;;
advance:
{% endif %}
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.groups }} group ;;
    HALT ;;
