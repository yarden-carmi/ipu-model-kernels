{% macro row(ds, top, base, advance, limit, loop) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ top }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 {% if advance %}; INC {{ advance }} 1 {% endif %};;
    MULT.VE LR0 {{ base }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; BLT.S {{ advance or 'LR1' }} {{ limit }} {{ loop }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SUB LR4 LR0 CR1 ; BEQ {{ cr.chunks }} CR1 single_select ;;
    BEQ {{ cr.last }} {{ cr.dispatch }}.L dense_select ;;
group:
    SET LR3 CR1 ;;
    BEQ LR3 {{ cr.chunks }} tail ;;
chunk:
    {{ row(cr.ds_pair ~ '.H', cr.top, cr.base, 'LR3', cr.chunks, 'chunk') }}
tail:
    {{ row(cr.ds_pair ~ '.L', cr.top, cr.base, 'LR2', cr.groups, 'group') }}
    HALT ;;
dense_select:
    BEQ {{ cr.qf_in0 }}.L {{ cr.dispatch }}.H attention ;;
dense:
    {{ row(cr.ds_pair ~ '.H', cr.top, cr.base, '', cr.rows, 'dense') }}
    HALT ;;
attention:
    {{ row(cr.ds_pair ~ '.H', cr.attention_top, cr.attention_base, '', cr.rows, 'attention') }}
    HALT ;;
single_select:
    SET LR2 {{ cr.rows }} ; BEQ {{ cr.last }} {{ cr.dispatch }}.L dense_select ;;
    DEC LR2 1 ; SUB LR1 LR0 CR1 ; SET LR3 {{ cr.rows }} ;;
    DEC LR3 2 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
    BEQ LR1 LR2 single_last ;;
single_loop:
    MULT.RC.VE LR0 {{ cr.top }} 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 {{ cr.base }} 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR1 1 ; BLT.S LR1 LR3 single_loop ;;
single_last:
    MULT.RC.VE LR0 {{ cr.top }} 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR0 {{ cr.base }} 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
    HALT ;;
