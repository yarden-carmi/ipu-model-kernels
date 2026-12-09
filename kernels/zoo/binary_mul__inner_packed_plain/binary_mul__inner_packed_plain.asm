{% macro row(ds, counter, limit, target, next_load=false, scaled=false) %}
    MULT.VE LR0 {% if scaled %}{{ cr.fp_hi }}{% else %}CR1{% endif %} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC {{ counter }} 1 ;;
    {% if scaled %}MULT.VE LR0 {{ cr.fp_lo }} 0 LR0 {{ ds }} {{ cr.qf_in0 }}.L ; ACC.SUB ;{% endif %} ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 {% if next_load %}; LD.MULT R0 LR1 {{ cr.in0 }}{% endif %} ; INC LR2 1 ; BLT.S {{ counter }} {{ limit }} {{ target }} ;;
{% endmacro %}
    BNE {{ cr.qf_in0 }} {{ cr.qf_out0 }} scaled_start ;;
{% for mode in ['plain', 'scaled'] %}
{{ mode }}_start:
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SUB LR2 LR0 CR1 ;;
    BEQ {{ cr.tiles }} CR1 {{ mode }}_single_group ;;
{{ mode }}_group:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR4 CR1 ;;
    BEQ LR4 {{ cr.tiles }} {{ mode }}_tail ;;
{{ mode }}_chunk:
    {{ row(cr.full ~ '.L', 'LR4', cr.tiles, mode ~ '_chunk', true, mode == 'scaled') }}
{{ mode }}_tail:
    {{ row(cr.valid ~ '.L', 'LR3', cr.groups, mode ~ '_group', false, mode == 'scaled') }}
    HALT ;;
{{ mode }}_single_group:
    {% if mode == 'plain' %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR3 CR1 ;;
    BEQ {{ cr.groups_minus_one }} CR0 plain_pipeline_last ;;
plain_pipeline:
    MULT.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.groups_minus_one }} plain_pipeline ;;
plain_pipeline_last:
    MULT.VE LR0 CR1 0 LR0 {{ cr.valid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.valid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    HALT ;;
    {% else %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; BEQ {{ cr.groups_minus_one }} CR0 {{ mode }}_single_tail ;;
{{ mode }}_single_loop:
    {{ row(cr.valid ~ '.L', 'LR3', cr.groups_minus_one, mode ~ '_single_loop', true, mode == 'scaled') }}
{{ mode }}_single_tail:
    {{ row(cr.valid ~ '.L', 'LR3', cr.groups, mode ~ '_single_tail', false, mode == 'scaled') }}
    HALT ;;
    {% endif %}
{% endfor %}
