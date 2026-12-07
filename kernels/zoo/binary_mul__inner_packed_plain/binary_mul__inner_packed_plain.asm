{% macro row(ds, next_row=false, branch='') %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1
    ; INC LR1 1 ; INC LR2 1
    {% if next_row %}; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %}
    {% if branch %}; {{ branch }}{% endif %} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR2 CR0 ; SET LR1 CR0 ;;
    DEC LR1 1 ;;
plane:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR3 LR2 {{ cr.full_limit }} ; BEQ {{ cr.plane_rows }} CR1 tail ;;
full:
    {{ row(cr.ds_full, true, 'BLT.S LR2 LR3 full') }}
tail:
    {{ row(cr.ds_tail, false, 'BLT.S LR2 ' ~ cr.last_row ~ ' plane') }}
    HALT ;;
