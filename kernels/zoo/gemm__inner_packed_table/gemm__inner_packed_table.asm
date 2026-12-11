{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.full ~ '.L' %}
{% set tiles = (2*n+127)//128 %}
{% set width = in0_d3 %}
{% set pack = [in0_d2, [1,128//width]|max]|min %}
{% set pitch = ((in0_d2+pack-1)//pack)*((width+127)//128) %}
{% set xgroups = cr.special ~ '.H' %}
{% set store_fn = 'identity' if act_out0 == 'hardswish' else 'generic' %}
{% macro imm(r,v) %}
    SET {{ r }} CR0 ;;
    {% for i in range(v.bit_length()-1,-1,-1) %}
    {% if not loop.first %}ADD {{ r }} {{ r }} {{ r }} ;;{% endif %}
    {% if (v//(2**i))%2 %}INC {{ r }} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
{% macro mac(extra='') %}
    MULT.RC.VE LR0 LR8 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.w }} LR0 {{ extra }} ;;
{% endmacro %}
{% macro phase(p) %}
    SET LR11 LR2 ; SET LR7 {{ cr.tap_count }}.L ; SET LR8 LR1 ;;
    {% if p %}INC LR8 1 ;{% endif %} LD.MULT R0 LR11 {{ cr.in0 }} ;;
tap_{{ p }}:
    {{ mac('; ADD LR11 LR11 ' ~ cr.spatial ~ '.L') }}
    {{ mac('; DEC LR7 1') }}
    {{ mac('; BEQ LR7 CR0 ' ~ ('post_mac' if p else 'phase_end_0')) }}
    LD.MULT R0 LR11 {{ cr.in0 }} ; B tap_{{ p }} ;;
{% if not p %}phase_end_0:{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut }} LR0 ;;
    INC LR0 1 ;;
{% endfor %}
    SET LR0 CR0 ; SET LR10 {{ cr.spatial }}.H ; SET LR13 CR0 ;;
    SET LR1 CR0 ; SET LR14 CR0 ;;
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
{% if width % 2 %}
    BNE LR14 {{ xgroups }} live_second ;;
    ADD LR6 LR6 {{ cr.tap_count }}.H ; B post_mac ;;
live_second:
{% endif %}
    {{ phase(1) }}
post_mac:
{% if act_out0 == 'hardswish' %}
    LD.MULT R0 LR0 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.MAX ;;
    SET LR7 CR0 ; SET LR8 CR0 ;;
    INC LR7 2 ; LD.MULT R0 LR7 {{ cr.guard }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.guard }} ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR8 ;;
{% for i in range(7) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; INC LR8 1 ; ACTIVATE.QUANTIZE generic {{ ds }} {{ oq }} {{ cr.tmp }} LR8 ;;
{% endfor %}
    INC LR7 1 ; LD.MULT R0 LR7 {{ cr.guard }} ; SET LR8 CR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.tmp }} LR0 ;;
{% for i in range(8) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ ds }} {{ oq }} ; ACC.ADD{{ '.FIRST' if loop.first else '' }}{% if not loop.last %} ; INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0{% endif %} ;;
{% endfor %}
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
    BEQ LR14 {{ xgroups }} odd_group ;;
{% endif %}
    BEQ LR9 LR12 store_tail ;;
store_full:
    ACTIVATE.QUANTIZE {{ store_fn }} {{ ds }} {{ oq }} {{ cr.out0 }} LR3 ; B stored ;;
store_tail:
    ACTIVATE.QUANTIZE {{ store_fn }} {{ cr.tail }}.L {{ oq }} {{ cr.out0 }} LR3 ; B stored ;;
{% if in0_d3 % 2 %}
odd_group:
    BLT.S LR9 LR15 store_full ;;
    BEQ LR9 LR15 store_odd ;;
    ACTIVATE.QUANTIZE identity {{ cr.special }}.L {{ oq }} {{ cr.out0 }} LR3 ; B stored ;;
store_odd:
    ACTIVATE.QUANTIZE {{ store_fn }} {{ cr.tail }}.H {{ oq }} {{ cr.out0 }} LR3 ;;
{% endif %}
stored:
    INC LR3 1 ; BLT.S LR9 LR12 tile ;;
    BEQ LR14 {{ xgroups }} end_x ;;
{% if width > 128 %}
    INC LR1 1 ;;
    INC.MODP2 LR1 CR1 7 ;;
    BNE LR1 CR0 group ;;
    INC LR2 1 ; B group ;;
{% else %}
    INC LR1 2 ; B group ;;
{% endif %}
end_x:
    SET LR14 CR0 ; INC LR13 1 ;;
{% if pack == 1 %}
    SET LR1 CR0 ; INC LR2 1 ;;
{% else %}
    INC LR1 {{ 1 if width % 2 else 2 }} ;;
    {{ imm('LR7',pack*width) }}
    BNE LR1 LR7 height_test ;;
    SET LR1 CR0 ; INC LR2 1 ;;
height_test:
{% endif %}
    {{ imm('LR7',in0_d2) }}
    BNE LR13 LR7 group ;;
    DEC LR10 1 ;;
    BEQ LR10 CR0 done ;;
    {{ imm('LR7',(k-1)*pitch + (1 if in0_d2%pack else 0)) }}
    ADD LR2 LR2 LR7 ; SET LR1 CR0 ; SET LR13 CR0 ; B group ;;
done:
    HALT ;;
