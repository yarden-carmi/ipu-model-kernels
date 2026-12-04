{% macro product(coefficient, acc, ds) %}
    MULT.VE LR0 {{ coefficient }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.{{ acc }} ;;
{% endmacro %}
{% macro row(ds, counter, bound, label) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {{ product(cr.fp_top, 'ADD.FIRST', ds) }}
    {{ product(cr.fp_base, 'SUB', ds) }}
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR1 1 ; INC LR4 1 ; INC {{ counter }} 1 ; BLT.S {{ counter }} {{ bound }} {{ label }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR4 {{ cr.minus_one }} ;;
group:
    SET LR3 CR1 ;;
chunk:
    BEQ LR3 {{ cr.chunks }} tail ;;
    {{ row(cr.ds_pair ~ '.H', 'LR3', cr.chunks_limit, 'chunk') }}
tail:
    {{ row(cr.ds_pair ~ '.L', 'LR2', cr.groups_limit, 'group') }}
    HALT ;;
