{% set tiles = (s0_n+127)//128 %}
{% set full = cr.widths ~ '.L' %}
{% set tail = cr.widths ~ '.H' %}
{% set logits = cr.internal ~ '.L' %}
{% set expo = cr.internal ~ '.H' %}
{% set pieces = 16 %}
{% set scalars = (pieces+1)*tiles %}
{% macro num(r,n) %}
    SET {{ r }} CR0 ;;
{% for p in range(3,-1,-1) %}
{% if n >= 128**p or p == 0 %}
{% if n >= 128**(p+1) %}
{% for i in range(7) %}    ADD {{ r }} {{ r }} {{ r }} ;;{% endfor %}
{% endif %}
{% if (n//128**p)%128 %}    INC {{ r }} {{ (n//128**p)%128 }} ;;{% endif %}
{% endif %}
{% endfor %}
{% endmacro %}
{% macro lut(base) %}
    SET LR1 CR0 ;;
    DEC LR1 1 ;;
{% for i in range(5) %}    LD.LUT {{ i }} {{ base }} LR1 ; INC LR1 1 ;;{% endfor %}
{% endmacro %}

    SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR13 CR0 ;;
    SET LR15 CR0 ; INC LR13 128 ;;
    DEC LR11 1 ;;
    SET LR15 {{ cr.tiles }}.H ;;
{{ num('LR14',out0_d0) }}
batch:
    SET LR10 CR0 ;;
{{ num('LR12',out0_d1) }}
head:
{{ num('LR7',s0_m) }}
row:
    SUB LR5 LR0 CR1 ;;
    SET LR4 {{ cr.tiles }}.L ;;
    DEC LR4 1 ;;
tile:
    INC LR5 1 ; SET LR6 LR8 ; LD.MULT R0 LR8 {{ cr.in0 }} ;;
    ADD LR2 LR9 LR5 ; SET LR3 CR0 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ;;
{% macro mac(first=false) -%}
    MULT.RC.VE LR0 LR10 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.ADD{{ '.FIRST' if first else '' }}
{%- endmacro %}
    {{ mac(true) }} ; LD.MULT R0 LR6 {{ cr.in0 }} ; INC LR6 1 ; ADD LR2 LR2 {{ cr.tiles }}.L ;;
    LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ; INC LR3 2 ;;
reduce:
    {{ mac() }} ; LD.MULT R0 LR6 {{ cr.in0 }} ; INC LR6 1 ; ADD LR2 LR2 {{ cr.tiles }}.L ;;
    LD.MULT.CYCLIC LR2 {{ cr.in1 }} LR0 ; INC LR3 1 ; BLT.S LR3 {{ cr.single }}.H reduce ;;
    {{ mac() }} ; ACTIVATE.QUANTIZE identity {{ full }} {{ logits }} {{ cr.work }} LR5 ;;
    SET LR1 LR5 ;;
{% for p in range(pieces-1) %}
    LD.MULT R0 LR1 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ logits }} ; ACC.SUB ; ADD LR1 LR1 {{ cr.tiles }}.L ; ACTIVATE.QUANTIZE identity {{ full }} {{ logits }} {{ cr.work }} LR1 ;;
{% endfor %}
    BLT.S LR5 LR4 tile ;;

{# Reassemble the logits from smallest to largest residual. #}
{% macro restore(scalar=false) %}
    ADD LR1 LR2 LR6 ; LD.MULT R0 LR1 {{ cr.work }} ;;
{% for p in range(pieces) %}
    {% if scalar %}MULT.EE{% else %}MULT.VE{% endif %} LR0 CR1 0 LR0 {{ full }} {{ logits }} ; ACC.ADD{{ '.FIRST' if loop.first else '' }}{% if not loop.last %} ; SUB LR1 LR1 {{ cr.tiles }}.L ; LD.MULT R0 LR1 {{ cr.work }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro save_anchor() %}
    SET LR1 LR5 ; ACTIVATE.QUANTIZE identity {{ cr.single }}.L {{ logits }} {{ cr.work }} LR1 ;;
{% for p in range(5) %}
    LD.MULT R1 LR1 {{ cr.work }} ;;
    MULT.EE LR13 CR1 0 LR0 {{ full }} {{ logits }} ; ACC.SUB ; INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ cr.single }}.L {{ logits }} {{ cr.work }} LR1 ;;
{% endfor %}
{% endmacro %}
{% macro center() %}
    {{ restore() }}
    SET LR1 LR5 ; LD.MULT R1 LR1 {{ cr.work }} ;;
{% for p in range(6) %}
    MULT.EE LR13 CR1 0 LR0 {{ full }} {{ logits }} ; ACC.SUB{% if not loop.last %} ; INC LR1 1 ; LD.MULT R1 LR1 {{ cr.work }}{% endif %} ;;
{% endfor %}
{% endmacro %}
    SUB LR3 LR5 CR1 ; SET LR2 CR0 ;;
{{ num('LR6',(pieces-1)*tiles) }}
{{ num('LR5',scalars) }}
    {{ restore(true) }}
    {{ save_anchor() }}
{{ num('LR4',24) }}
refine:
    SET LR2 CR0 ;;
{% macro premax(ds) %}
    {{ center() }}
    ADD LR1 LR2 LR6 ;;
    ADD LR1 LR1 {{ cr.tiles }}.L ; ACTIVATE.QUANTIZE relu {{ ds }} {{ expo }} {{ cr.work }} LR1 ;;
{% endmacro %}
{% if tiles > 1 %}
refine_full:
    {{ premax(full) }}
    INC LR2 1 ; BLT.S LR2 LR3 refine_full ;;
{% endif %}
    {{ premax(tail) }}
    SET LR2 CR0 ; ADD LR1 LR6 {{ cr.tiles }}.L ; LD.MULT R0 LR1 {{ cr.work }} ;;
{% if tiles > 1 %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ expo }} ; AGG.MAX.FIRST LR0 {{ full }} ; INC LR2 1 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.work }} ;;
{% if tiles > 2 %}
refine_max:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ expo }} ; AGG.MAX LR0 {{ full }} ; INC LR2 1 ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.work }} ;;
    BGT.S LR2 LR3 refine_max_done ;;
    B refine_max ;;
refine_max_done:
{% endif %}
{% endif %}
    SET LR1 LR5 ;;
    INC LR1 6 ;;
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ expo }} ; AGG.MAX{{ '.FIRST' if tiles == 1 else '' }} LR0 {{ tail }} ; ACTIVATE.QUANTIZE identity {{ cr.single }}.L {{ expo }} {{ cr.work }} LR1 ;;
    LD.MULT R1 LR1 {{ cr.work }} ;;
    MULT.EE LR13 {{ cr.scale }} 0 LR0 {{ full }} {{ expo }} ; ACC.ADD.FIRST ;;
    MULT.EE LR13 {{ cr.scale }} 0 LR0 {{ full }} {{ expo }} ; ACC.ADD ;;
{% for i in range(2) %}
    MULT.EE LR13 CR1 0 LR0 {{ full }} {{ expo }} ; ACC.SUB ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.single }}.L {{ logits }} {{ cr.work }} LR1 ;;
    SET LR1 LR5 ;;
    INC LR1 5 ;;
    LD.MULT R1 LR1 {{ cr.work }} ;;
{% for p in range(6) %}
    MULT.EE LR13 CR1 0 LR0 {{ full }} {{ logits }} ; ACC.ADD{{ '.FIRST' if loop.first else '' }}{% if not loop.last %} ; DEC LR1 1 ; LD.MULT R1 LR1 {{ cr.work }}{% endif %} ;;
{% endfor %}
    SET LR1 LR5 ;;
    INC LR1 6 ;;
    LD.MULT R1 LR1 {{ cr.work }} ;;
    MULT.EE LR13 CR1 0 LR0 {{ full }} {{ logits }} ; ACC.ADD ;;
    {{ save_anchor() }}
    DEC LR4 1 ; BGT.S LR4 CR1 refine ;;

{{ lut(cr.lut_exp2) }}
    SET LR1 LR5 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ logits }} ; ACC.ADD.FIRST ; INC LR1 6 ; ACTIVATE.QUANTIZE exp2 {{ cr.single }}.L {{ logits }} {{ cr.work }} LR1 ;;
    LD.MULT R1 LR1 {{ cr.work }} ;;
{% for i in range(32) %}
    MULT.EE LR13 CR1 0 LR0 {{ full }} {{ logits }} ; ACC.SUB{{ '.FIRST' if loop.first else '' }} ;;
{% endfor %}
    INC LR1 1 ; ACTIVATE.QUANTIZE identity {{ cr.single }}.L {{ logits }} {{ cr.work }} LR1 ;;
    LD.MULT R1 LR1 {{ cr.work }} ;;
{% for i in range(3) %}
    MULT.EE LR13 CR1 0 LR0 {{ full }} {{ logits }} ; ACC.ADD ;;
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.single }}.L {{ logits }} {{ cr.work }} LR1 ;;
    DEC LR1 1 ; LD.MULT R0 LR1 {{ cr.work }} ;;
{% for i in range(4) %}
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ logits }} ; ACC.ADD ;;
{% endfor %}
    ACTIVATE.QUANTIZE exp2 {{ cr.single }}.L {{ expo }} {{ cr.work }} LR1 ;;
    SET LR2 CR0 ;;
{% macro exp(ds) %}
    {{ center() }}
    SET LR1 LR5 ;;
    INC LR1 7 ; LD.MULT R1 LR1 {{ cr.work }} ;;
    MULT.EE LR13 CR1 0 LR0 {{ full }} {{ logits }} ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ logits }} {{ cr.work }} LR2 ;;
    LD.MULT R0 LR2 {{ cr.work }} ; ADD LR1 LR2 LR6 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ logits }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ logits }} {{ cr.work }} LR1 ;;
    MULT.VE LR0 {{ cr.scale }} 0 LR0 {{ ds }} {{ logits }} ; ACC.SUB.FIRST ; LD.MULT R0 LR1 {{ cr.work }} ;;
    MULT.VE LR0 {{ cr.scale }} 0 LR0 {{ ds }} {{ logits }} ; ACC.SUB ;;
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ logits }} ; ACC.MAX ; ACTIVATE.QUANTIZE identity {{ ds }} {{ logits }} {{ cr.work }} LR2 ;;
    LD.MULT R0 LR2 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ logits }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ ds }} {{ logits }} {{ cr.work }} LR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ logits }} ; ACC.SUB.FIRST ; LD.MULT R0 LR1 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ logits }} ; ACC.SUB ;;
    ACTIVATE.QUANTIZE exp2 {{ ds }} {{ expo }} {{ cr.work }} LR2 ;;
{% endmacro %}
{% if tiles > 1 %}
exponent_full:
    {{ exp(full) }}
    INC LR2 1 ; BLT.S LR2 LR3 exponent_full ;;
{% endif %}
    {{ exp(tail) }}

{{ lut(cr.lut_reciprocal) }}
    SET LR4 LR5 ;;
    SET LR2 CR0 ;;
    LD.MULT R0 LR2 {{ cr.work }} ;;
{% if tiles > 1 %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ expo }} ; AGG.SUM.FIRST LR0 {{ full }} ; LD.MULT R0 LR2 {{ cr.work }} ; INC LR2 1 ;;
{% if tiles > 2 %}
sum_full:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ expo }} ; AGG.SUM LR0 {{ full }} ; LD.MULT R0 LR2 {{ cr.work }} ; INC LR2 1 ; BLT.S LR2 LR3 sum_full ;;
{% endif %}
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ tail }} {{ expo }} ; AGG.SUM{{ '.FIRST' if tiles == 1 else '' }} LR0 {{ tail }} ; ACTIVATE.QUANTIZE reciprocal {{ cr.single }}.L {{ expo }} {{ cr.work }} LR4 ;;
    LD.MULT R1 LR4 {{ cr.work }} ; SET LR2 CR0 ;;
    LD.MULT.CYCLIC LR2 {{ cr.work }} LR0 ;;
    SET LR1 LR5 ;;
    INC LR1 6 ; LD.MULT R0 LR1 {{ cr.work }} ;;
{% macro norm(ds, next=false) -%}
    MULT.RC.VE LR0 LR13 0 LR0 {{ ds }} {{ expo }} ; ACC.ADD.FIRST{% if next %} ; LD.MULT.CYCLIC LR2 {{ cr.work }} LR0 ; INC LR2 1{% endif %} ;;
    MULT.EE LR0 CR1 0 LR0 {{ ds }} {{ expo }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ 'relu' if act_out0 | default('identity') == 'identity' else act_out0 }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11
{%- endmacro %}
{% if tiles > 1 %}
normalize_full:
    {{ norm(full,true) }} ; INC LR11 1 ; BGT.S LR2 LR3 normalize_tail ;;
    B normalize_full ;;
normalize_tail:
{% endif %}
    {{ norm(tail) }} ; INC LR11 1 ; INC LR8 {{ s0_k }} ;;
    BLT.S LR8 LR15 row_next ;;
    SUB LR8 LR8 {{ cr.tiles }}.H ; INC LR10 1 ;;
row_next:
    DEC LR7 1 ; BGT.S LR7 CR1 row ;;
{{ num('LR1',tiles*s0_k) }}
    ADD LR9 LR9 LR1 ;;
    DEC LR12 1 ; BGT.S LR12 CR1 head ;;
{% if in0_d0 > 1 %}
    SET LR8 LR15 ; ADD LR15 LR15 {{ cr.tiles }}.H ;;
{% else %}
    SET LR8 CR0 ; SET LR10 CR0 ;;
{% endif %}
{% if in1_d0 == 1 %}    SET LR9 CR0 ;;{% endif %}
    DEC LR14 1 ; BGT.S LR14 CR1 batch ;;
    HALT ;;
