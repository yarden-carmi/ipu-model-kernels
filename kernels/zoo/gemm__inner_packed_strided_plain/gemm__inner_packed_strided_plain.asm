{% set full = cr.ds_pair ~ '.L' %}
{% set one = cr.ds_pair ~ '.H' %}
{% set q = cr.qf_affine ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro at(r,n) %}
    SET {{ r }} CR0 ;;
    {% if n %} INC {{ r }} {{ n }} ;;{% endif %}
{% endmacro %}
{% macro vec(op='ADD', fmt=q, scalar='CR1') -%}
MULT.VE LR0 {{ scalar }} 0 LR0 {{ full }} {{ fmt }} ; ACC.{{ op }}
{%- endmacro %}
{% macro store(r, ds=full, fn='identity') -%}
ACTIVATE.QUANTIZE {{ fn }} {{ ds }} {{ q }} {{ cr.tmp }} {{ r }}
{%- endmacro %}
{% macro encode(r, count, ds=full) %}
    {{ store(r,ds) }} ;;
    {% for p in range(count-1) %}
    LD.MULT R0 {{ r }} {{ cr.tmp }} ;;
    {{ vec('SUB') }} ; INC {{ r }} 1 ; {{ store(r,ds) }} ;;
    {% endfor %}
{% endmacro %}
{% macro average() %}
    {{ at('LR1',0) }}
    {{ encode('LR1',2,one) }}
    SET LR1 CR0 ; LD.MULT R0 LR0 {{ cr.tmp }} ;;
    {% for p in range(3) %}
    LD.MULT.CYCLIC LR1 {{ cr.scalars }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ; INC LR1 1 ;;
    {% endfor %}
    SET LR1 CR1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    {% for p in range(2) %}
    {{ at('LR1',p) }}
    LD.MULT.CYCLIC LR1 {{ cr.scalars }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    {% endfor %}
{% endmacro %}
{% macro load_lut() %}
    SET LR1 CR0 ;;
    {% for i in range(5) %}
    {% if i %}INC LR1 1 ;{% endif %} LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR1 ;;
    {% endfor %}
{% endmacro %}
    {{ load_lut() }}
    SET LR0 CR0 ; SET LR14 CR0 ; SET LR13 CR0 ;;
    {{ at('LR12',127) }}
    {{ at('LR11',128) }}
    {{ at('LR5',0) }}
    INC LR5 128 ;; INC LR5 128 ;;
row:
    SET LR4 CR0 ; SET LR8 CR0 ; SET LR9 LR13 ;;
    DEC LR4 1 ;;
    {{ at('LR10',6 * (s0_n // 128)) }}
    {{ at('LR7',8) }}
tile:
    SET LR2 LR14 ; SET LR6 {{ cr.groups }} ; SET LR1 LR8 ;;
    LD.MULT R0 LR1 {{ cr.affine }} ;;
    {{ vec('ADD.FIRST') }} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.affine }} ;;
    {{ vec() }} ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR0 ; INC LR4 1 ;;
block:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
lane:
    {% for p in range(2) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.weights }} LR0 ; INC LR4 1{% if loop.first %} ; INC LR3 1{% endif %}{% if loop.last %} ; BLT.S LR3 LR12 lane{% endif %} ;;
    {% endfor %}
    INC LR2 1 ; DEC LR6 1 ;;
    BNE LR6 CR0 block ;;
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    {{ vec(fmt=cr.qf_in1 ~ '.L') }} ;;
    {{ encode('LR7',3) }}
    INC LR7 1 ; INC LR8 6 ; INC LR9 1 ;;
    DEC LR4 1 ; BNE LR8 LR10 tile ;;
    SET LR10 LR7 ;;

    {# Sum the three components of each fused linear/add tile. #}
    {{ at('LR1',8) }}
    {{ vec('ADD.FIRST', scalar='CR0') }} ;;
sum:
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR1 1 ;;
    BLT.S LR1 LR10 sum ;;
    {{ average() }}
    {{ at('LR1',2) }}
    {{ encode('LR1',2) }}
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR11 ;;
    DEC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    {{ at('LR7',8) }}
center:
    SET LR1 LR7 ;;
    {% for p in range(3) %}
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    {{ vec('ADD.FIRST' if loop.first else 'ADD') }} ; INC LR1 1 ;;
    {% endfor %}
    {% for r in ['LR0','LR11'] %}
    MULT.RC.VE {{ r }} CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
    {% endfor %}
    {{ encode('LR7',2) }}
    INC LR7 2 ;;
    BLT.S LR7 LR10 center ;;

    {{ vec('ADD.FIRST', scalar='CR0') }} ;;
    {{ at('LR7',8) }}
variance:
    LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.tmp }} ;;
    {% for p in range(2) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ;;
    {% endfor %}
    LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR5 ;;
    MULT.RC.VS LR5 0 LR0 {{ full }} {{ q }} ; AGG.SUM LR0 {{ full }} ; INC LR7 2 ;;
    BLT.S LR7 LR10 variance ;;
    {{ average() }}
    {{ at('LR1',3) }}
    LD.MULT R0 LR1 {{ cr.scalars }} ;;
    {{ vec() }} ;;
    {{ at('LR1',6) }}
    {{ store('LR1',fn='rsqrt') }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR11 ;;
    {{ at('LR1',4) }}
    {{ encode('LR1',2) }}
    LD.MULT R1 LR1 {{ cr.tmp }} ;;
    DEC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR11 R1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    {{ at('LR1',4) }}
    {{ encode('LR1',2) }}
    {{ at('LR1',4) }}
    LD.MULT R0 LR1 {{ cr.scalars }} ;;
    {{ vec('ADD.FIRST') }} ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    {% for p in range(2) %}
    MULT.RC.VV LR11 R0 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;{% if loop.first %} INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;{% endif %};
    {% endfor %}
    {{ store('LR1') }} ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.scalars }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; {{ store('LR1') }} ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.RC.VV LR11 R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR11 CR1 0 LR0 {{ full }} {{ q }} ; ACC.ADD ;;
    {{ at('LR1',2) }}
    {{ encode('LR1',2) }}
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR11 ;;
    DEC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;

    {{ at('LR7',8) }}
    {{ at('LR8',2) }}
output:
    SET LR1 LR8 ;;
    {% for p in range(2) %}
    LD.MULT R0 LR1 {{ cr.affine }} ;;
    {% for rc in ['LR0','LR11'] %}
    MULT.RC.VV {{ rc }} R0 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if p == 0 and loop.first %}.FIRST{% endif %} ;;
    {% endfor %}
    INC LR1 1 ;;
    {% endfor %}
    {{ at('LR1',4) }}
    {{ encode('LR1',2) }}
    SET LR1 LR7 ;;
    LD.MULT R1 LR1 {{ cr.tmp }} ;;
    INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    {{ at('LR1',4) }}
    {% for p in range(2) %}
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR5 ;;
    {% for r in ['R1','R0'] %}
    MULT.RC.VV LR5 {{ r }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD{% if p == 0 and loop.first %}.FIRST{% endif %} ;;
    {% endfor %}
    INC LR1 1 ;;
    {% endfor %}
    SET LR1 LR8 ;;
    INC LR1 2 ;;
    {% for p in range(2) %}
    LD.MULT R0 LR1 {{ cr.affine }} ;;
    {{ vec() }} ; INC LR1 1 ;;
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
    INC LR13 1 ; INC LR7 3 ; INC LR8 6 ;;
    BLT.S LR7 LR10 output ;;
    SET LR14 LR2 ;;
    BLT.S LR13 LR15 row ;;
    HALT ;;
