{# RHS packs 32 features, four batch lanes per feature. Four mask slots
   isolate a feature's batch group in each aligned 16-lane window. #}
{% macro imm(reg, value) %}
    SET {{ reg }} CR0 ;;
    {% for bit in range(16) %}
        {% if value >= (2 ** (15-bit)) %}
            {% if bit and value >= (2 ** (16-bit)) %} ADD {{ reg }} {{ reg }} {{ reg }} ;; {% endif %}
            {% if (value // (2 ** (15-bit))) % 2 %} INC {{ reg }} 1 ;; {% endif %}
        {% endif %}
    {% endfor %}
{% endmacro %}
{% macro select_byte(index, constant) %}
    SET LR15 CR0 ;;
    {% if index %} INC LR15 {{ index }} ;; {% endif %}
    MULT.EE LR0 {{ constant }} 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR15 {{ cr.achunk }}.H ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR6 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_in0 }}.L {{ cr.mask }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.mask }} ;;
    MULT.EE LR0 {{ cr.grow }} 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    {{ select_byte(0,cr.bit0) }}
    {{ select_byte(16,cr.bit4) }}
    {{ select_byte(33,cr.bit0) }}
    {{ select_byte(49,cr.bit4) }}
    ACTIVATE.QUANTIZE identity {{ cr.ds }}.L {{ cr.qf_in0 }}.L {{ cr.mask }} LR0 ;;
    LD.MASK LR0 {{ cr.mask }} ; DEC LR3 1 ;;
    {{ imm('LR4', in0_d0) }}
{% set start = in0_d1*k if in1_d2 == 3*in0_d1*k else 0 %}
group:
    {{ imm('LR5', n) }}
column:
    {{ imm('LR7', start) }}
    {{ imm('LR10', in0_d1) }}
    SET LR8 LR1 ;;
head:
    {{ imm('LR11', m) }}
    SET LR9 LR8 ; SET LR14 CR0 ;;
query:
    SET LR15 LR6 ; SET LR0 LR7 ; SET LR13 CR0 ;;
normalize:
    DEC LR0 32 ;;
    BLT.S LR0 CR0 normalized ;;
    INC LR15 1 ; B normalize ;;
normalized:
    SET LR0 CR0 ; LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR14 {{ cr.k_ds }}.H ; LD.MULT.CYCLIC LR15 {{ cr.rhs }} LR0 ;;
    SET LR0 LR7 ; SET LR12 {{ cr.k_ds }}.L ; DEC LR13 1 ;;
    {# Recover the start lane independently of the packed row address. #}
    INC.MODP2 LR0 CR0 5 ;;
    ADD LR0 LR0 LR0 ;;
    ADD LR0 LR0 LR0 ;;
quad:
    {% for slot in range(4) %}
    MULT.RC.VE LR0 LR13 {{ slot }} LR2 {{ cr.ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR14 {{ cr.k_ds }}.H ; INC LR13 1 {% if slot == 3 %}; DEC LR12 1 ; BEQ LR12 CR1 query_done {% endif %};;
    {% endfor %}
    INC LR0 16 ; BLT.S LR0 {{ cr.bcol }}.H quad ;;
    INC LR15 1 ; SET LR0 CR0 ;;
    LD.MULT.CYCLIC LR15 {{ cr.rhs }} LR0 ; B quad ;;
query_done:
    ADD LR9 LR9 {{ cr.astep_tail }} ; DEC LR11 1 ; INC.MODP2 LR14 CR1 7 ;;
    BEQ LR14 CR0 full ;;
    BNE LR11 CR0 query ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; B head_done ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; BNE LR11 CR0 query ;;
head_done:
    {% for slot in range(4) %}
    ADD LR7 LR7 {{ cr.k_ds }}.L ;;
    {% endfor %}
    ADD LR8 LR8 {{ cr.achunk }}.L ; DEC LR10 1 ; BNE LR10 CR1 head ;;
    ADD LR6 LR6 {{ cr.bcol }}.L ; DEC LR5 1 ; BNE LR5 CR1 column ;;
    SUB LR1 LR9 {{ cr.astep_tail }} ; SET LR6 CR0 ;;
    ADD LR1 LR1 CR1 ; INC LR2 1 ; DEC LR4 1 ; BNE LR4 CR1 group ;;
    HALT ;;
