{% if in0_d1 < 128 and 128 % in0_d1 == 0 and in0_d3 % 4 == 0 %}
{% set group = [4, 128 // in0_d1] | min %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR10 CR0 ;;
    INC LR2 128 ; SET LR11 CR0 ; SET LR14 {{ cr.groups }} ;;
    DEC LR10 1 ; DEC LR11 1 ;;
    DEC LR14 1 ;;
    SET LR15 CR0 ; INC LR15 {{ in0_d1 - 2 }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.c0 }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.c2 }} LR1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.c1 }} LR2 ;;
packed_group:
{% for j in range(group) %}
    LD.MULT R0 LR10 {{ cr.in0 }} ; INC LR10 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR12 CR0 ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR12 {{ j }} ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_in0 }}.L {{ cr.tmp }} LR12 ;;
{% endfor %}
    SET LR7 CR0 ; DEC LR7 1 ;;
{% for j in range(group) %}
    SET LR12 CR0 ; SET LR6 CR0 ; INC LR12 {{ j }} ;;
    DEC LR6 1 ;;
    LD.MULT R0 LR12 {{ cr.tmp }} ;;
gather_{{j}}:
    MULT.EE LR6 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.one }}.L ; INC LR6 1 ; INC LR7 1 ; BLT.S LR6 LR15 gather_{{j}} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR11 1 ; DEC LR14 1 ; BNE LR14 CR0 packed_group ;;
    HALT ;;
{% else %}
{# Bias enters R_ACC via a unit multiply; the split scale retains affine precision. #}
{% macro affine(next_load, update, branch) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ update }} ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ADD LR11 LR11 {{ cr.blocks }} ; {% if next_load %}{{ next_load }} ; {% endif %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; {{ branch }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ; SET LR14 {{ cr.groups }} ;;
    INC LR1 128 ; INC LR2 128 ; DEC LR14 1 ;;
    INC LR2 128 ;;
chunk:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ; SET LR12 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ; SET LR10 LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ; SUB LR11 LR6 {{ cr.blocks }} ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ; BEQ LR14 CR0 tail ;;
pixel:
    {{ affine('ADD LR10 LR10 ' ~ cr.blocks ~ ' ; LD.MULT R0 LR10 ' ~ cr.in0, 'INC LR12 1', 'BLT.S LR12 LR14 pixel') }}
tail:
    {{ affine('', 'INC LR6 1', 'BLT.S LR6 ' ~ cr.blocks ~ ' chunk') }}
    HALT ;;
{% endif %}
