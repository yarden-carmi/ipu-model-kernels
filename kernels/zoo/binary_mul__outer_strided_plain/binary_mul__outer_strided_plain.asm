{# Spatial rows are already in output order after the view transpose. #}
{% macro affine(next, update, branch) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR10 1 ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR11 1 ; {{ update }} ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; {% if next %}{{ next }} ; {% endif %}{% if branch %}{{ branch }} ; {% endif %};;
{% endmacro %}
{% macro fast_affine(next, update, branch) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR10 1 ; INC LR11 1 ; {{ update }} ;;
    MULT.RC.VE LR2 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ; {% if next %}{{ next }} ; {% endif %}{% if branch %}{{ branch }} ; {% endif %};;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR7 CR1 ;;
    INC LR2 128 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR10 1 ; SET LR8 CR0 ; SET LR6 CR0 ;;
    INC LR8 4 ; BNE {{ cr.qf_in0 }}.L {{ cr.qf_out0 }}.L fast_select ;;
channel:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ; SET LR9 {{ cr.blocks }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ; BNE LR9 LR8 generic ;;
    {% for i in range(3) %}
    {{ affine('LD.MULT R0 LR11 ' ~ cr.in0, '', '') }}
    {% endfor %}
tail:
    {{ affine('', 'INC LR6 1', 'BLT.S LR6 ' ~ cr.channels ~ ' channel') }}
    INC LR7 1 ; SET LR6 CR0 ; BLT.S LR7 {{ cr.batches }} channel ;;
    HALT ;;
generic:
    DEC LR9 1 ;;
    BEQ LR9 CR0 tail ;;
generic_row:
    {{ affine('LD.MULT R0 LR11 ' ~ cr.in0, 'DEC LR9 1', 'BLT.S CR0 LR9 generic_row') }}
    BEQ CR0 CR0 tail ;;
fast_select:
    SET LR9 CR0 ;;
    INC LR9 64 ;;
    BLT.S LR9 {{ cr.channels }} fast_channel ;;
    BEQ CR0 CR0 channel ;;
fast_channel:
    LD.MULT.CYCLIC LR6 {{ cr.c3 }} LR0 ; SET LR9 {{ cr.blocks }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ;;
    LD.MULT R0 LR11 {{ cr.in0 }} ; BNE LR9 LR8 fast_generic ;;
    {% for i in range(3) %}
    {{ fast_affine('LD.MULT R0 LR11 ' ~ cr.in0, '', '') }}
    {% endfor %}
fast_tail:
    {{ fast_affine('', 'INC LR6 1', 'BLT.S LR6 ' ~ cr.channels ~ ' fast_channel') }}
    INC LR7 1 ; SET LR6 CR0 ; BLT.S LR7 {{ cr.batches }} fast_channel ;;
    HALT ;;
fast_generic:
    DEC LR9 1 ;;
    BEQ LR9 CR0 fast_tail ;;
fast_generic_row:
    {{ fast_affine('LD.MULT R0 LR11 ' ~ cr.in0, 'DEC LR9 1', 'BLT.S CR0 LR9 fast_generic_row') }}
    BEQ CR0 CR0 fast_tail ;;
