{% macro row(ds, top, base, advance, limit, loop) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ top }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 {% if advance %}; INC {{ advance }} 1 {% endif %};;
    MULT.VE LR0 {{ base }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; BLT.S {{ advance or 'LR1' }} {{ limit }} {{ loop }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SUB LR4 LR0 CR1 ; BNE {{ cr.qf_in0 }}.L {{ cr.dispatch }}.H identity_group ;;
    BEQ {{ cr.last }} {{ cr.dispatch }}.L dense_select ;;
group:
    SET LR3 CR1 ;;
    BEQ LR3 {{ cr.chunks }} tail ;;
chunk:
    {{ row(cr.ds_pair ~ '.H', cr.top, cr.base, 'LR3', cr.chunks, 'chunk') }}
tail:
    {{ row(cr.ds_pair ~ '.L', cr.top, cr.base, 'LR2', cr.groups, 'group') }}
    HALT ;;
identity_group:
    SET LR3 CR1 ;;
    BEQ LR3 {{ cr.chunks }} identity_tail ;;
identity_chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR3 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR4 1 ; BLT.S LR3 {{ cr.chunks }} identity_chunk ;;
identity_tail:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR2 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR4 1 ; BLT.S LR2 {{ cr.groups }} identity_group ;;
    HALT ;;
dense_select:
    BEQ {{ cr.qf_in0 }}.L {{ cr.dispatch }}.H dense ;;
    LD.MULT R0 LR0 {{ cr.in0 }} ; SET LR1 CR0 ; DEC LR4 1 ;;
identity_loop:
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR4 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR1 {{ cr.rows }} identity_loop ;;
    HALT ;;
dense:
    {{ row(cr.ds_pair ~ '.H', cr.top, cr.base, '', cr.rows, 'dense') }}
    HALT ;;
attention:
    {{ row(cr.ds_pair ~ '.H', cr.attention_top, cr.attention_base, '', cr.rows, 'attention') }}
    HALT ;;
