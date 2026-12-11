{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set tiles = (2*n+127)//128 %}
{% set pitch = (2*k+127)//128 %}
{% macro imm(r,v) %}
    SET {{ r }} CR0 ;;
    {% for i in range((v+254)//255) %}
    INC {{ r }} {{ [255,v-255*i]|min }} ;;
    {% endfor %}
{% endmacro %}
{% macro mac(extra='') %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 {{ extra }} ;;
{% endmacro %}
{% macro phase(p) %}
    SET LR11 LR2 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    {% if p*k%128+k <= 128 %}INC LR7 1 ;;{% endif %}
    {% if p*k//128 %}INC LR11 {{ p*k//128 }} ;;{% endif %}
    {% if p*k%128 %}INC LR8 {{ p*k%128 }} ;;{% endif %}
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
tap_{{ p }}:
    {{ mac() }}
    {{ mac() }}
    {% if p*k%128+k > 128 %}
    {{ mac('; INC LR7 1 ; INC.MODP2 LR8 CR1 7') }}
    BEQ LR7 {{ cr.tap_count }}.L phase_end_{{ p }} ;;
    BNE LR8 CR0 tap_{{ p }} ;;
    INC LR11 1 ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
    B tap_{{ p }} ;;
    {% else %}
    {{ mac('; INC LR7 1 ; INC LR8 1 ; BLT.S LR7 ' ~ cr.tap_count ~ '.L tap_' ~ p) }}
    {% endif %}
phase_end_{{ p }}:
    NOP ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
    INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR10 CR0 ; SET LR14 CR0 ;;
    {{ imm('LR13',(in0_d3+1)//2) }}
    {{ imm('LR12',tiles) }}
    {{ imm('LR15',(n+127)//128) }}
    {{ imm('LR4',n//128) }}
group:
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR9 CR0 ;;
    INC LR14 1 ;;
tile:
    LD.MULT R0 LR5 {{ cr.b }} ;;
{% for i in range(3) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD{{ '.FIRST' if i == 0 else '' }} ; INC LR5 1 {% if not loop.last %}; LD.MULT R0 LR5 {{ cr.b }}{% else %}; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0{% endif %} ;;
{% endfor %}
    BLT.S LR9 LR15 first_pixel ;;
    ADD LR6 LR6 {{ cr.tap_count }}.H ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 ; B second_pixel ;;
first_pixel:
    {{ phase(0) }}
    BGE.S LR9 LR4 second_pixel ;;
    ADD LR6 LR6 {{ cr.tap_count }}.H ; B post_mac ;;
second_pixel:
    {{ phase(1) }}
post_mac:
{% if act_out0 == 'hardswish' %}
    LD.MULT R0 LR0 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ;;
{% elif act_out0 == 'hardsigmoid' %}
    SET LR7 CR1 ;;
    LD.MULT R0 LR7 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; ACTIVATE.QUANTIZE relu6 {{ ds }} {{ iq }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.guard }} LR0 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.SUB ;;
{% endif %}
    INC LR9 1 ;;
{% if in0_d3 % 2 %}
    BEQ LR14 LR13 odd_group ;;
{% endif %}
    BEQ LR9 LR12 store_tail ;;
store_full:
    ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.out0 }} LR3 ; B stored ;;
store_tail:
    ACTIVATE.QUANTIZE generic {{ cr.tail }}.L {{ oq }} {{ cr.out0 }} LR3 ; B stored ;;
{% if in0_d3 % 2 %}
odd_group:
    BLT.S LR9 LR15 store_full ;;
    BEQ LR9 LR15 store_odd ;;
    ACTIVATE.QUANTIZE identity {{ cr.special }}.L {{ oq }} {{ cr.out0 }} LR3 ; B stored ;;
store_odd:
    ACTIVATE.QUANTIZE generic {{ cr.tail }}.H {{ oq }} {{ cr.out0 }} LR3 ;;
{% endif %}
stored:
    INC LR3 1 ; BLT.S LR9 LR12 tile ;;
{% if in0_d3 % 2 %}
    BNE LR14 LR13 next_group ;;
    SET LR14 CR0 ;;
next_group:
{% endif %}
    INC LR2 {{ pitch }} ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.groups }} group ;;
    HALT ;;
