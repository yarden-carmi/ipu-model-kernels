{% macro row(ds, top, base, advance, limit, loop) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ top }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 {% if advance %}; INC {{ advance }} 1 {% endif %};;
    MULT.VE LR0 {{ base }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; BLT.S {{ advance or 'LR1' }} {{ limit }} {{ loop }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    BNE LR5 LR6 identity_select ;;
    SUB LR4 LR0 CR1 ; BEQ {{ cr.last }} {{ cr.dispatch }}.L dense_select ;;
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
identity_select:
    BEQ {{ cr.chunks }} CR1 identity_dense ;;
    SET LR3 CR0 ; SUB LR4 LR0 CR1 ;;
identity_group:
    SET LR2 CR0 ;;
identity_chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ;;
    BEQ LR2 {{ cr.chunks }} identity_tail ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR1 1 ; B identity_chunk ;;
identity_tail:
    INC LR3 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR1 1 ; BLT.S LR3 {{ cr.groups }} identity_group ;;
    HALT ;;
identity_dense:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    SUB LR2 LR0 CR1 ;;
    BEQ {{ cr.rows }} CR1 identity_dense_last ;;
identity_dense_loop:
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; BLT.S LR1 LR7 identity_dense_loop ;;
identity_dense_last:
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    HALT ;;
