{% macro affine(next_load, branch) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR12 1 ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ADD LR11 LR11 {{ cr.blocks }} ; {{ next_load }} ;;
    MULT.RC.VE LR3 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; {{ branch }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR6 CR0 ; SET LR14 {{ cr.in0_d1 }} ;;
    INC LR1 128 ; INC LR2 128 ; INC LR3 192 ;;
    INC LR2 128 ; INC LR3 192 ; DEC LR14 1 ;;
chunk:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ; SET LR7 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ; SET LR8 LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ; SET LR9 LR6 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c3 }} LR3 ;;
batch:
    SET LR10 LR8 ; SUB LR11 LR9 {{ cr.blocks }} ; SET LR12 CR0 ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ; BEQ LR14 CR0 tail ;;
pixel:
    {{ affine('ADD LR10 LR10 ' ~ cr.pixel_stride ~ ' ; LD.MULT R0 LR10 ' ~ cr.in0, 'BLT.S LR12 LR14 pixel') }}
tail:
    {{ affine('NOP', 'NOP') }}
    ADD LR8 LR8 {{ cr.blocks }} ; ADD LR9 LR9 {{ cr.batch_rows }} ; INC LR7 1 ;;
    BLT.S LR7 LR15 batch ;;
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.blocks }} chunk ;;
    HALT ;;
