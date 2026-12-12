{# The upstream unary_clamp width-lane layout requires gathering height;
   prefer.in0 requests height lanes instead. The finite negative gain saturates
   the gate even for the smallest nonzero input. #}
{% macro border(tag) %}
    SET LR9 CR0 ;;
{{ tag }}:
    LD.MULT R0 LR3 {{ cr.a }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.out_blocks }} {{ tag }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    SET LR5 CR0 ;;
plane:
    {{ border('left_border') }}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
column:
    ADD LR2 LR5 LR8 ; SET LR10 CR1 ; SET LR11 {{ cr.height }} ;;
block:
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
gather:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.EE LR7 {{ cr.gain }} 0 LR0 {{ cr.full_one }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR10 {{ cr.full_one }}.H ; ADD LR2 LR2 LR12 ; DEC LR11 1 ;;
    INC.MODP2 LR10 CR1 7 ;;
    BEQ LR11 CR0 choose ;;
    BNE LR10 CR0 gather ;;
choose:
    ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.gate }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    LD.MULT R0 LR3 {{ cr.step }} ;;
    MULT.RC.VE LR0 {{ cr.sixth }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.gate }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{ cr.a }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; BNE LR11 CR0 block ;;
    BNE LR10 CR0 column_done ;;
    LD.MULT R0 LR3 {{ cr.a }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
column_done:
    INC LR6 1 ; INC.MODP2 LR7 CR1 7 ;;
    BNE LR7 CR0 no_chunk ;;
    INC LR8 1 ;;
no_chunk:
    BLT.S LR6 LR13 column ;;
    {{ border('right_border') }}
    ADD LR5 LR5 LR14 ; INC LR4 1 ;;
    BLT.S LR4 LR15 plane ;;
    HALT ;;
