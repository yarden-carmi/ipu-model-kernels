{% set d = cr.tail ~ '.L' %}
{% set q = cr.dotds ~ '.H' %}
{% set u = cr.soft ~ '.H' %}
{% set one = cr.soft ~ '.L' %}
{% macro lut(base) %}
    SET LR11 CR0 ;;
    DEC LR11 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ base }} LR11 ; INC LR11 1 ;;
{% endfor %}
{% endmacro %}
{% macro dot() %}
    MULT.RC.VV LR2 R0 0 LR0 {{ cr.dotds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR9 {{ cr.dotds }}.L
{%- endmacro %}
{# Center a compensated pair. A bound on the residual guarantees that
   clipping far below the coarse maximum cannot remove the true maximum. #}
{% macro center() %}
    ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR10 ;;
    LD.MULT R0 LR10 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; AGG.MAX.FIRST LR0 {{ d }} ;;
    MULT.VE LR0 {{ cr.log }} 0 LR0 {{ d }} {{ q }} ; AGG.MAX LR0 {{ d }} ;;
    LD.MULT R0 LR6 {{ cr.bias }} ;;
    MULT.EE LR10 CR1 0 LR0 {{ one }} {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.work }} LR8 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; AGG.MAX.FIRST LR0 {{ d }} ; ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.work }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.work }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.EE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB ;;
    LD.MULT R0 LR10 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD ;;
    LD.MULT R0 LR8 {{ cr.work }} ;;
    MULT.EE LR0 {{ cr.log }} 0 LR0 {{ d }} {{ q }} ; ACC.MAX ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR15 CR0 ;;
    INC LR15 128 ;;
    SET LR12 CR0 ; SET LR13 CR0 ;;
batch:
    SET LR3 LR12 ; SET LR4 CR0 ;;
    INC LR4 {{ out0_d1 }} ;;
head:
    SET LR7 CR0 ; SET LR13 CR0 ;;
    INC LR13 {{ s0_m }} ;;
query:
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; SET LR8 LR5 ; SET LR9 CR0 ;;
    LD.MULT R0 LR8 {{ cr.in1 }} ; DEC LR9 1 ; SET LR11 LR14 ;;
{% if s0_n > 1 %}
    DEC LR11 2 ;;
key:
    {{ dot() }} ; INC LR8 1 ; INC LR9 1 ; LD.MULT R0 LR8 {{ cr.in1 }} ; BLT.S LR9 LR11 key ;;
{% endif %}
    {{ dot() }} ; INC LR9 1 ;;
    LD.MULT R0 LR7 {{ cr.bias }} ; SET LR10 CR1 ; SET LR8 CR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ;;
    SET LR9 CR0 ;;
    INC LR9 3 ;;
refine:
{{ center() }}
    DEC LR9 1 ;;
    BLT.S CR0 LR9 refine ;;
    ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ cr.work }} LR10 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; AGG.MAX.FIRST LR0 {{ d }} ; ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.work }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.work }} ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB.FIRST ;;
    MULT.EE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.ADD ;;
    LD.MULT R0 LR10 {{ cr.work }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; ACC.SUB ;;
    LD.MULT R0 LR6 {{ cr.bias }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ d }} {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE relu {{ d }} {{ cr.tail }}.H {{ cr.work }} LR0 ;;
{{ lut(cr.lut_exp2) }}
    LD.MULT R0 LR0 {{ cr.work }} ;;
    MULT.VE LR0 {{ cr.log }} 0 LR0 {{ d }} {{ cr.tail }}.H ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ d }} {{ u }} {{ cr.work }} LR0 ;;
{{ lut(cr.lut_reciprocal) }}
    LD.MULT.CYCLIC LR0 {{ cr.work }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ d }} {{ u }} ; AGG.SUM.FIRST LR0 {{ d }} ; ACTIVATE.QUANTIZE reciprocal {{ one }} {{ u }} {{ cr.work }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.work }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ d }} {{ u }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ d }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR2 {{ s0_k }} ; INC LR7 1 ;;
    BLT.S LR2 LR15 next_query ;;
    SET LR2 CR0 ; INC LR1 1 ;;
next_query:
    DEC LR13 1 ;;
    BNE LR13 CR0 query ;;
    INC LR5 {{ s0_n }} ; DEC LR4 1 ;;
{% if out0_d0 > 1 %}
    INC LR3 {{ (out0_d0 - 1) * s0_m }} ;;
{% endif %}
    BLT.S CR0 LR4 head ;;
{% if out0_d0 > 1 %}
    SET LR11 CR0 ;;
    INC LR11 {{ (out0_d0 - 1) * s0_m }} ;;
    INC LR12 {{ s0_m }} ; BLT.S LR11 LR12 done ;;
    B batch ;;
{% endif %}
done:
    HALT ;;
