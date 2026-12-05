{% macro row(ds, top, base, advance, limit, loop) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ top }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 {% if advance %}; INC {{ advance }} 1 {% endif %};;
    MULT.VE LR0 {{ base }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; BLT.S {{ advance or 'LR1' }} {{ limit }} {{ loop }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SUB LR4 LR0 CR1 ; BEQ {{ cr.last }} {{ cr.dispatch }}.L dense_select ;;
group:
    SET LR3 CR1 ;;
    BEQ LR3 {{ cr.chunks }} tail ;;
chunk:
    {{ row(cr.ds_pair ~ '.H', cr.attention_top, cr.attention_base, 'LR3', cr.chunks, 'chunk') }}
tail:
    {{ row(cr.ds_pair ~ '.L', cr.attention_top, cr.attention_base, 'LR2', cr.groups, 'group') }}
    HALT ;;
dense_select:
    BEQ CR0 CR0 attention ;;
dense:
    {{ row(cr.ds_pair ~ '.H', cr.top, cr.base, '', cr.rows, 'dense') }}
    HALT ;;
attention:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR5 {{ cr.rows }} ;;
    DEC LR5 1 ; BEQ LR5 CR0 attention_tail ;;
    DEC LR5 1 ;;
attention_loop:
    MULT.VE LR0 {{ cr.attention_top }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.attention_base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; BLT.S LR1 LR5 attention_loop ;;
attention_tail:
    MULT.VE LR0 {{ cr.attention_top }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.attention_base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ;;
    HALT ;;
