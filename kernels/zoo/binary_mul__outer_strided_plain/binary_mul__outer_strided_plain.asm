{% macro affine(next, update, branch) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR10 1 ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR11 1 ; {{ update }} ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; {% if next %}{{ next }} ; {% endif %}{% if branch %}{{ branch }} ; {% endif %};;
{% endmacro %}
{% macro firstrow() %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR11 1 ; LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR7 CR0 ;;
    INC LR2 128 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR10 1 ; SET LR8 CR0 ;;
    INC LR8 4 ;;
batch:
    SET LR6 CR0 ;;
    BNE {{ cr.blocks }} LR8 channel ;;
    SET LR13 CR0 ; SET LR14 {{ cr.channels }} ;;
    DEC LR14 1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ; BEQ LR14 CR0 fast_final ;;
fast_loop:
    {{ firstrow() }}
    {% for i in range(2) %}
    {{ affine('LD.MULT R0 LR11 ' ~ cr.in0, '', '') }}
    {% endfor %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR10 1 ; INC LR6 1 ; INC LR11 1 ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR11 {{ cr.in0 }} ; INC LR13 1 ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; LD.MULT.CYCLIC LR13 {{ cr.c0 }} LR0 ; BLT.S LR6 LR14 fast_loop ;;
fast_final:
    {{ firstrow() }}
    {% for i in range(2) %}
    {{ affine('LD.MULT R0 LR11 ' ~ cr.in0, '', '') }}
    {% endfor %}
    {{ affine('', '', '') }}
    BEQ CR0 CR0 batch_end ;;
channel:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ; SET LR9 {{ cr.blocks }} ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ; BNE LR9 LR8 generic ;;
    {{ firstrow() }}
    {% for i in range(2) %}
    {{ affine('LD.MULT R0 LR11 ' ~ cr.in0, '', '') }}
    {% endfor %}
tail:
    {{ affine('', 'INC LR6 1', 'BLT.S LR6 ' ~ cr.channels ~ ' channel') }}
batch_end:
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.batches }} batch ;;
    HALT ;;
generic:
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ;;
    DEC LR9 1 ;;
    BEQ LR9 CR0 tail ;;
generic_row:
    {{ affine('LD.MULT R0 LR11 ' ~ cr.in0, 'DEC LR9 1', 'BLT.S CR0 LR9 generic_row') }}
    BEQ CR0 CR0 tail ;;
