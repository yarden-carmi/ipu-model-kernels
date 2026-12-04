{% macro affine(next, update, branch, prefetch='') %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR10 1 ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR11 1 ; {% if update %}{{ update }} ; {% endif %}{% if prefetch %}{{ prefetch }} ; {% endif %};;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; {% if next %}{{ next }} ; {% endif %}{% if branch %}{{ branch }} ; {% endif %};;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR7 CR0 ;;
    INC LR2 128 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR10 1 ; SET LR8 CR0 ;;
    INC LR8 4 ;;
    BNE {{ cr.blocks }} LR8 batch ;;
    SET LR14 {{ cr.channels }} ;;
    DEC LR14 1 ;;
{% macro four_rows(pipeline) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR10 1 ; LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR11 1 ; LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; LD.MULT R0 LR11 {{ cr.in0 }} ;;
    {% for i in range(2) %}
    {{ affine('LD.MULT R0 LR11 ' ~ cr.in0, '', '') }}
    {% endfor %}
    {% if pipeline %}
    {{ affine('LD.MULT R0 LR11 ' ~ cr.in0, 'INC LR6 1', 'BLT.S LR6 LR14 fast_channel', 'LD.MULT.CYCLIC LR6 ' ~ cr.c0 ~ ' LR0') }}
    {% else %}
    {{ affine('', '', '') }}
    {% endif %}
{% endmacro %}
fast_batch:
    SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ; BEQ LR14 CR0 fast_tail ;;
fast_channel:
    {{ four_rows(true) }}
fast_tail:
    {{ four_rows(false) }}
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.batches }} fast_batch ;;
    HALT ;;
batch:
    SET LR6 CR0 ;;
channel:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ; SET LR9 {{ cr.blocks }} ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ;;
    DEC LR9 1 ;;
    BEQ LR9 CR0 tail ;;
generic_row:
    {{ affine('LD.MULT R0 LR11 ' ~ cr.in0, 'DEC LR9 1', 'BLT.S CR0 LR9 generic_row') }}
tail:
    {{ affine('', 'INC LR6 1', 'BLT.S LR6 ' ~ cr.channels ~ ' channel') }}
    INC LR7 1 ;;
    BLT.S LR7 {{ cr.batches }} batch ;;
    HALT ;;
