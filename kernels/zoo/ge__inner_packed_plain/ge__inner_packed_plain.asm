{% macro border(tag, count) %}
    SET LR9 CR0 ;;
{{ tag }}:
    LD.MULT R0 LR3 {{ cr.a }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ; INC LR9 1 ;;
    BLT.S LR9 {{ count }} {{ tag }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR8 CR0 ;;
    LD.MULT R1 LR0 {{ cr.ones }} ; INC LR8 128 ;;
batch_loop:
    {{ border('top', 'LR12') }}
    SET LR5 CR0 ;;
height_loop:
    SET LR6 CR0 ;;
width_loop:
    SET LR7 CR0 ; SET LR9 LR2 ; SET LR10 LR6 ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
gather:
    LD.MULT R0 LR9 {{ cr.in0 }} ; INC LR7 1 ;;
    MULT.EE LR10 {{ cr.gain }} 0 LR0 {{ cr.full_one }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR7 {{ cr.full_one }}.H ;;
    ADD LR10 LR10 LR13 ;;
    BLT.S LR10 LR8 no_carry ;;
    SUB LR10 LR10 LR8 ; INC LR9 1 ;;
no_carry:
    BLT.S LR7 LR11 gather ;;
    ACTIVATE.QUANTIZE relu6 {{ cr.full }}.L {{ cr.qf_in0 }}.L {{ cr.gate }} LR0 ; LD.MULT R0 LR3 {{ cr.step }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.gate }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{ cr.a }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    INC LR3 1 ;;
    INC LR6 1 ;;
    BLT.S LR6 LR13 width_loop ;;
    INC LR5 1 ;;
    BLT.S LR5 {{ cr.height }} height_loop ;;
    {{ border('bottom', 'LR12') }}
    ADD LR2 LR2 {{ cr.input_plane_rows }} ;;
    INC LR4 1 ;;
    BLT.S LR4 LR15 batch_loop ;;
    HALT ;;
