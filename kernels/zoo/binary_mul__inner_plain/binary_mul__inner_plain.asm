{% macro row(ds, top, base, advance, limit, loop) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ top }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 {% if advance %}; INC {{ advance }} 1 {% endif %};;
    MULT.VE LR0 {{ base }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; BLT.S {{ advance or 'LR1' }} {{ limit }} {{ loop }} ;;
{% endmacro %}
{% macro pipelined_row(ds, preload, finish, loop) %}
    MULT.VE LR0 {{ cr.top }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 {{ cr.base }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 {% if preload %}; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 {% endif %}; INC LR4 1 {% if loop %}; INC LR2 1 ; BLT.S LR2 LR3 {{ loop }} {% endif %}{% if finish %}; HALT {% endif %};;
{% endmacro %}
{% macro pipelined_group(full, final, loop) %}
{% for i in range(full) %}
    {{ pipelined_row(cr.ds_pair ~ '.H', true, false, '') }}
{% endfor %}
    {{ pipelined_row(cr.ds_pair ~ '.L', not final, final, loop) }}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SUB LR4 LR0 CR1 ; BEQ {{ cr.last }} {{ cr.dispatch }}.L dense_select ;;
    SET LR3 CR1 ;; 
    INC LR3 1 ;;
    BEQ {{ cr.chunks }} LR3 pair_setup ;;
    INC LR3 1 ;;
    BNE {{ cr.chunks }} LR3 group ;;
    SET LR3 {{ cr.groups }} ;;
    DEC LR3 1 ;;
    DEC LR3 1 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ {{ cr.groups }} CR1 triple_last ;;
triple_loop:
    {{ pipelined_group(2, false, 'triple_loop') }}
triple_last:
    {{ pipelined_group(2, true, '') }}
pair_setup:
    SET LR3 {{ cr.groups }} ;;
    DEC LR3 1 ;;
    DEC LR3 1 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ {{ cr.groups }} CR1 pair_last ;;
pair_loop:
    {{ pipelined_group(1, false, 'pair_loop') }}
pair_last:
    {{ pipelined_group(1, true, '') }}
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
