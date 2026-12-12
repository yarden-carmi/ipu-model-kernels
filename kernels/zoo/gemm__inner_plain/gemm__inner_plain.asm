{% set full = cr.gemm_fmt ~ '.H' %}
{% set iq = cr.gemm_fmt ~ '.L' %}
{% set oq = cr.result_fmt ~ '.L' %}
{% set tiles = (n + 127) // 128 %}
{% macro mac(slot, scalar, first=false) %}
MULT.RC.VE {{ slot }} {{ scalar }} 0 LR0 {{ full }} {{ iq }} ; ACC.ADD{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro limit(reg, value) %}
{% if value < 256 %}
    SET {{ reg }} CR0 ;;
{% if value < 0 %}
    DEC {{ reg }} {{ -value }} ;;
{% elif value %}
    INC {{ reg }} {{ value }} ;;
{% endif %}
{% else %}
    {{ limit(reg, value//16) }}
{% for bit in range(4) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% endfor %}
{% if value%16 %}
    INC {{ reg }} {{ value%16 }} ;;
{% endif %}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ; SET LR8 CR0 ; SET LR12 CR0 ;;
    DEC LR5 1 ;;
    {{ limit('LR13', m-1) }}
    {{ limit('LR10', (k-1)//128) }}
    {{ limit('LR7', tiles-1) }}
row:
    SET LR4 CR0 ; SET LR6 CR0 ;;
    DEC LR4 1 ;;
tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ mac('LR0', 'CR1', true) }} ; LD.MULT.CYCLIC LR4 {{ cr.wlo }} LR1 ;;
    {{ mac('LR1', 'CR1') }} ; SET LR2 LR8 ; SET LR9 CR0 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
reduction:
    SET LR3 CR0 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; DEC LR3 1 ; BEQ LR9 LR10 last_chunk ;;
{% macro lanes(label, count) %}
{% if count > 1 %}
{{ label }}:
    {{ mac('LR0', 'LR3') }} ; LD.MULT.CYCLIC LR4 {{ cr.wlo }} LR1 ; INC LR3 1 ;;
    {{ mac('LR1', 'LR3') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; BLT.S LR3 LR11 {{ label }} ;;
{% endif %}
    {{ mac('LR0', 'LR3') }} ; LD.MULT.CYCLIC LR4 {{ cr.wlo }} LR1 ; INC LR3 1 ;;
{% endmacro %}
{% if k > 128 %}
    {{ limit('LR11', 126) }}
    {{ lanes('lane',128) }}
    {{ mac('LR1', 'LR3') }} ; INC LR2 1 ; INC LR9 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; B reduction ;;
{% endif %}
last_chunk:
    {{ limit('LR11', (k-1)%128 - 1 if k%128 != 1 else 0) }}
    {{ lanes('last_lane', (k-1)%128+1) }}
    {{ mac('LR1','LR3') }} ; BEQ LR6 LR7 tile_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ oq }} {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR6 1 ; B tile ;;
tile_tail:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.result_fmt }}.H {{ oq }} {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR8 {{ (in0_d2+127)//128 }} ; INC LR12 1 ; BLT.S LR12 LR13 row ;;

{# Appended key: merge the projected head with the cache's partial row. #}
{% set kd = out1_d3 %}
{% set key_offset = n - out1_d1 * kd - out2_d1 * out2_d3 %}
{% set act1 = act_out1 | default('identity') %}
{% set fmtout = cr.cache1_fmt ~ '.L' %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    DEC LR2 1 ;;
    {{ limit('LR7', out1_d0*out1_d1-1) }}
    {{ limit('LR5', key_offset//128) }}
    {{ limit('LR6', key_offset%128) }}
    {{ limit('LR10', 64 if kd == 64 and key_offset % 64 == 0 else 127) }}
key_head:
    SET LR1 LR8 ; SET LR4 CR0 ; SET LR14 CR0 ;;
    {{ limit('LR3', [0,in1_d2//2-1]|max) }}
    INC LR14 2 ;;
{% if in1_d2 >= 2 %}
key_pair:
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.cache_in_fmt }}.L ; ACC.ADD.FIRST ; INC LR1 {{ in1_d1 }} ; LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.cache_in_fmt }}.L ; ACC.STRIDE 64 off on LR14 ; INC LR1 {{ in1_d1 }} ; INC LR2 1 ; INC LR4 1 ; ACTIVATE.QUANTIZE {{ act1 }} {{ cr.copy_fmt }}.H {{ fmtout }} {{ cr.out1 }} LR2 ; BLT.S LR4 LR3 key_pair ;;
{% endif %}
{% if in1_d2 % 2 %}
    LD.MULT R0 LR1 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.cache_in_fmt }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.out0 }} ; INC LR1 1 ;;
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{ full }} {{ oq }} ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.out0 }} ;;
{% endif %}
{% if kd == 64 and key_offset % 64 == 0 %}
    {{ limit('LR9',2*(in1_d2%2)) }}
    BEQ LR6 CR0 key_low ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ oq }} ; ACC.STRIDE 64 off on_inv LR9 ; B key_store ;;
key_low:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ oq }} ; ACC.STRIDE 64 off on LR9 ;;
key_store:
    ACTIVATE.QUANTIZE {{ act1 }} {{ cr.cache1_fmt }}.H {{ fmtout }} {{ cr.out1 }} LR2 ; INC LR2 1 ; INC LR6 64 ; BEQ LR6 LR10 key_wrap ;;
    B key_next ;;
key_wrap:
    SET LR6 CR0 ; INC LR5 1 ;;
{% else %}
    {{ limit('LR9', kd*(in1_d2%2)) }}
    {{ limit('LR11', kd*(in1_d2%2+1)-1) }}
key_feature:
    MULT.EE LR6 CR1 0 LR0 {{ full }} {{ oq }} ; AGG.SUM.FIRST LR9 {{ cr.copy_fmt }}.L ; BEQ LR6 LR10 key_feature_wrap ;;
    INC LR6 1 ;;
key_feature_next:
    INC LR9 1 ; BLT.S LR9 LR11 key_feature ;;
    ACTIVATE.QUANTIZE {{ act1 }} {{ cr.cache1_fmt }}.H {{ fmtout }} {{ cr.out1 }} LR2 ; INC LR2 1 ; B key_next ;;
key_feature_wrap:
    SET LR6 CR0 ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.out0 }} ; B key_feature_next ;;
{% endif %}
key_next:
    INC LR8 1 ; BLT.S LR8 LR7 key_head ;;

{# The cache view strides by all heads in time. Gather that stored
   token-major data into each required time-lane output row. #}
{% set val_offset = n - out2_d1 * out2_d3 %}
{% set act2 = act_out2 | default('identity') %}
{% set fmtout = cr.cache2_fmt ~ '.L' %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    DEC LR2 1 ;;
    {{ limit('LR7', out2_d0*out2_d1*out2_d3) }}
    {{ limit('LR5', val_offset//128) }}
    {{ limit('LR6', val_offset%128) }}
    {{ limit('LR9', in2_d2%128) }}
    {{ limit('LR10', in2_d1*((in2_d3+127)//128)) }}
    {{ limit('LR11', out2_d3-1) }}
    {{ limit('LR12', [0,in2_d2//128-1]|max) }}
    SET LR13 CR0 ; SET LR14 CR0 ;;
value_channel:
    SET LR1 LR14 ;;
{% macro gather(label, count, complete) %}
{% if count > 0 %}
    SET LR3 CR0 ; LD.MULT R0 LR1 {{ cr.in2 }} ;;
    DEC LR3 1 ;;
    {{ limit('LR4', count-3 if count>1 else 0) }}
{% if count > 1 %}
{{ label }}_lane:
    MULT.EE LR13 CR1 0 LR0 {{ full }} {{ cr.cache_in_fmt }}.H ; AGG.SUM.FIRST LR3 {{ cr.copy_fmt }}.L ; INC LR3 1 ; ADD LR1 LR1 LR10 ; LD.MULT R0 LR1 {{ cr.in2 }} ; BLT.S LR3 LR4 {{ label }}_lane ;;
{% endif %}
    MULT.EE LR13 CR1 0 LR0 {{ full }} {{ cr.cache_in_fmt }}.H ; AGG.SUM.FIRST LR3 {{ cr.copy_fmt }}.L ; INC LR3 1 ; ADD LR1 LR1 LR10 {% if complete %}; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act2 }} {{ full }} {{ fmtout }} {{ cr.out2 }} LR2 {% else %}; LD.MULT R0 LR5 {{ cr.out0 }} {% endif %};;
{% elif not complete %}
    LD.MULT R0 LR5 {{ cr.out0 }} ;;
{% endif %}
{% endmacro %}
{% if 0 < in2_d2//128 <= 4 %}
{% for block in range(in2_d2//128) %}
    {{ gather('value_full_' ~ block,128,true) }}
{% endfor %}
{% elif in2_d2 >= 128 %}
    SET LR15 CR0 ;;
value_block:
    {{ gather('value_full',128,true) }}
    INC LR15 1 ; BLT.S LR15 LR12 value_block ;;
{% endif %}
    {{ gather('value_partial',in2_d2%128,false) }}
    {{ limit('LR4',127) }}
    MULT.EE LR6 CR1 0 LR0 {{ full }} {{ oq }} ; AGG.SUM.FIRST LR9 {{ cr.copy_fmt }}.L ; BEQ LR6 LR4 value_wrap ;;
    INC LR6 1 ;;
value_store:
    ACTIVATE.QUANTIZE {{ act2 }} {{ cr.cache2_fmt }}.H {{ fmtout }} {{ cr.out2 }} LR2 ; INC LR2 1 ; INC LR8 1 ; INC LR13 1 ; BEQ LR13 LR11 value_head ;;
value_next:
    BLT.S LR8 LR7 value_channel ;;
    HALT ;;
value_head:
    SET LR13 CR0 ; INC LR14 1 ; B value_next ;;
value_wrap:
    SET LR6 CR0 ; INC LR5 1 ; B value_store ;;
