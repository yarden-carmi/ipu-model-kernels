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
channel_{{ name }}:
    SET LR15 CR0 ; SET LR14 LR5 ;;
batch_{{ name }}:
    SET LR1 LR14 ; SET LR3 CR0 ; BEQ LR9 CR1 short_{{ name }} ;;
outer_{{ name }}:
    SET LR4 CR0 ;;
inner_{{ name }}:
    INC LR4 1 ;;
    BEQ LR4 LR9 tail_{{ name }} ;;
    {{ row(cr.full_ds ~ '.L', one) }}
    BEQ CR0 CR0 inner_{{ name }} ;;
tail_{{ name }}:
    {{ row(cr.input_tail ~ '.L', one) }}
    INC LR3 1 ;;
    BLT.S LR3 LR8 outer_{{ name }} ;;
    BEQ CR0 CR0 batch_end_{{ name }} ;;
short_{{ name }}:
    {{ row(cr.input_tail ~ '.L', one) }}
    INC LR3 1 ;;
    BLT.S LR3 LR8 short_{{ name }} ;;
batch_end_{{ name }}:
    ADD LR14 LR14 LR11 ; INC LR15 1 ;;
    BLT.S LR15 LR12 batch_{{ name }} ;;
    ADD LR5 LR5 LR10 ; INC LR6 1 ;;
    BLT.S LR6 LR13 channel_{{ name }} ;;
    HALT ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; DEC LR2 1 ; BEQ {{ cr.scale_one }} CR0 eighth ;;
    {{ process('one', true) }}
eighth:
    NOP ;;
    {{ process('eighth', false) }}
