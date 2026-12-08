{% macro row(ds, top, base, advance, limit, loop, branch='BLT.S') %}
    MULT.VE LR0 {{ top }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 {% if advance %}; INC {{ advance }} 1 {% endif %};;
    MULT.VE LR0 {{ base }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR4 1 ; {{ branch }} {{ advance or 'LR1' }} {{ limit }} {{ loop }} ;;
{% endmacro %}
{% macro copyrow(ds, control, prefetch=true) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if prefetch %}; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 {% endif %}; {{ control }} ;;
{% endmacro %}
{% macro triple_row(ds, final) %}
    MULT.VE LR0 {{ cr.top }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
    MULT.VE LR0 {{ cr.base }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR4 1 {% if final %}; INC LR2 1 ; BLT.S LR2 {{ cr.groups }} triple {% endif %};;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; BNE {{ cr.long_groups }} CR0 long_init ;;
    SUB LR4 LR0 CR1 ; BEQ {{ cr.ds_pair }}.L {{ cr.ds_pair }}.H dense_init ;;
    BEQ {{ cr.chunks }} CR1 partial_init ;;
    SET LR3 CR1 ;; 
    INC LR3 1 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; BNE {{ cr.chunks }} LR3 check_triple ;;
    SET LR3 {{ cr.groups }} ;;
    DEC LR3 1 ;;
    DEC LR3 1 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ {{ cr.groups }} CR1 pair_last ;;
pair_loop:
    MULT.VE LR0 {{ cr.top }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR4 1 ;;
    MULT.VE LR0 {{ cr.top }} 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.base }} 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR4 1 ; INC LR2 1 ; BLT.S LR2 LR3 pair_loop ;;
pair_last:
    MULT.VE LR0 {{ cr.top }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.base }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR4 1 ;;
    MULT.VE LR0 {{ cr.top }} 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.base }} 0 LR0 {{ cr.ds_pair }}.L {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds_pair }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; HALT ;;
group:
    SET LR3 CR1 ;;
    BEQ LR3 {{ cr.chunks }} tail ;;
chunk:
    {{ row(cr.ds_pair ~ '.H', cr.top, cr.base, 'LR3', cr.chunks, 'tail', 'BGE.S') }}
    {{ row(cr.ds_pair ~ '.H', cr.top, cr.base, 'LR3', cr.chunks, 'chunk') }}
tail:
    {{ row(cr.ds_pair ~ '.L', cr.top, cr.base, 'LR2', cr.groups, 'group') }}
    HALT ;;
partial_init:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
partial_loop:
    {{ row(cr.ds_pair ~ '.L', cr.top, cr.base, '', cr.rows, 'partial_loop') }}
    HALT ;;
check_triple:
    INC LR3 1 ;;
    BNE {{ cr.chunks }} LR3 group ;;
    INC LR2 1 ;;
triple:
    {{ triple_row(cr.ds_pair ~ '.H', false) }}
    {{ triple_row(cr.ds_pair ~ '.H', false) }}
    {{ triple_row(cr.ds_pair ~ '.L', true) }}
    HALT ;;
dense_init:
    SET LR5 CR1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {% for i in range(5) %}INC LR5 59 ;; {% endfor %}
    BEQ {{ cr.qf_in0 }}.L LR5 attention ;;
dense_select:
    {{ row(cr.ds_pair ~ '.H', cr.top, cr.base, '', cr.rows, 'dense_select') }}
    HALT ;;
attention:
    {{ row(cr.ds_pair ~ '.H', cr.attention_top, cr.attention_base, '', cr.rows, 'attention') }}
    HALT ;;
long_init:
    SUB LR4 LR0 CR1 ; SET LR5 {{ cr.groups }} ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    DEC LR5 1 ;;
    SET LR6 {{ cr.chunks }} ;;
    DEC LR6 1 ;;
long_group:
    SET LR3 CR1 ; BEQ {{ cr.chunks }} CR1 long_tail ;;
long_chunk:
    {{ copyrow(cr.ds_pair ~ '.H', 'INC LR4 1 ; INC LR3 1 ; BLT.S LR3 LR6 long_chunk') }}
long_tail:
    {{ copyrow(cr.ds_pair ~ '.L', 'INC LR4 1 ; INC LR2 1 ; BLT.S LR2 LR5 long_group') }}
    HALT ;;
