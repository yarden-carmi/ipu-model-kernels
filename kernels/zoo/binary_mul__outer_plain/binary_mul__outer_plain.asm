{% macro run(label, scale) %}
{{ label }}_group:
    SET LR4 CR0 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR2 1 ; BEQ {{ cr.chunk_last }} CR0 {{ label }}_tail ;;
{{ label }}_full:
    MULT.RC.VE LR0 {{ scale }} 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR2 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.chunk_loop }} {{ label }}_full ;;
{{ label }}_tail:
    MULT.RC.VE LR0 {{ scale }} 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.groups_last }} {{ label }}_group ;;
    HALT ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; DEC LR2 1 ; SET LR3 CR0 ; BEQ {{ cr.in0_d1 }} CR1 identity_group ;;
    {{ run('scaled', cr.scale) }}
    {{ run('identity', 'CR1') }}
