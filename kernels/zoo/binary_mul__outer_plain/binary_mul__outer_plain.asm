{% macro row(ds, counter, limit, target, next_load=false) %}
    MULT.VE LR0 {{ cr.fp_hi }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC {{ counter }} 1 ;;
    MULT.VE LR0 {{ cr.fp_lo }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 {% if next_load %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} ; INC LR2 1 ; BLT.S {{ counter }} {{ limit }} {{ target }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SUB LR2 LR0 CR1 ;;
    BEQ {{ cr.tiles }} CR1 single_group ;;
group:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR4 CR1 ;;
    BEQ LR4 {{ cr.tiles }} tail ;;
chunk:
    {{ row(cr.full ~ '.L', 'LR4', cr.tiles, 'chunk', true) }}
tail:
    {{ row(cr.valid ~ '.L', 'LR3', cr.groups, 'group') }}
    HALT ;;
single_group:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR4 {{ cr.groups }} ;;
    DEC LR4 1 ;;
    BEQ LR4 CR0 single_tail ;;
single_loop:
    {{ row(cr.valid ~ '.L', 'LR3', 'LR4', 'single_loop', true) }}
single_tail:
    {{ row(cr.valid ~ '.L', 'LR3', cr.groups, 'single_tail') }}
    HALT ;;
