{% macro row(ds, one) %}
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {% if one %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1
    {% else %}
    MULT.VE LR0 {{ cr.fp_top }} 0 LR0 {{ cr.full_ds }}.H {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
    MULT.VE LR0 {{ cr.fp_base }} 0 LR0 {{ cr.full_ds }}.H {{ cr.qf_in0 }}.L ; ACC.SUB ;;
    MULT.VE LR0 {{ cr.nx_scale }} 0 LR0 {{ cr.full_ds }}.H {{ cr.qf_in0 }}.L ; ACC.ADD
    {% endif %}
    ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
{% macro process(name, one) %}
group_{{ name }}:
    SET LR4 CR0 ;;
chunk_{{ name }}:
    INC LR4 1 ;;
    BNE LR5 LR8 normal_{{ name }} ;;
    BLT.S LR4 LR11 normal_{{ name }} ;;
    BEQ LR4 LR11 partial_{{ name }} ;;
    {{ row(cr.tail_mask ~ '.H', one) }}
    BEQ CR0 CR0 advance_{{ name }} ;;
partial_{{ name }}:
    {{ row(cr.tail_mask ~ '.L', one) }}
    BEQ CR0 CR0 advance_{{ name }} ;;
normal_{{ name }}:
    BEQ LR4 LR9 tail_{{ name }} ;;
    {{ row(cr.full_ds ~ '.L', one) }}
    BEQ CR0 CR0 advance_{{ name }} ;;
tail_{{ name }}:
    {{ row(cr.input_tail ~ '.L', one) }}
advance_{{ name }}:
    BLT.S LR4 LR9 chunk_{{ name }} ;;
    INC LR5 1 ; INC LR3 1 ;;
    BLT.S LR5 LR8 next_{{ name }} ;;
    BEQ LR5 LR8 next_{{ name }} ;;
    SET LR5 CR0 ;;
next_{{ name }}:
    BLT.S LR3 LR10 group_{{ name }} ;;
    BEQ LR3 LR10 group_{{ name }} ;;
    HALT ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR5 CR0 ; DEC LR2 1 ; BEQ {{ cr.scale_one }} CR0 eighth ;;
    {{ process('one', true) }}
eighth:
    NOP ;;
    {{ process('eighth', false) }}
