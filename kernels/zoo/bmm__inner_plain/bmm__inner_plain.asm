{% macro imm(reg, value) %}
    SET {{ reg }} CR0 ;;
    {% for bit in range(16) %}
        {% if value >= (2 ** (15-bit)) %}
            {% if bit and value >= (2 ** (16-bit)) %} ADD {{ reg }} {{ reg }} {{ reg }} ;; {% endif %}
            {% if (value // (2 ** (15-bit))) % 2 %} INC {{ reg }} 1 ;; {% endif %}
        {% endif %}
    {% endfor %}
{% endmacro %}
{% macro chunk(first, half) %}
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR8 {{ cr.in1 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.kwidth }}.{{ half }} {{ cr.qf_in0 }}.L ; AGG.SUM LR14 {{ cr.kwidth }}.{{ half }} ; INC LR9 1 ; INC LR8 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    DEC LR3 1 ;;
    {{ imm('LR4', in0_d0) }}
group:
    {{ imm('LR5', n) }}
column:
    {{ imm('LR10', in0_d1) }}
    SET LR6 LR1 ; SET LR7 LR2 ;;
head:
    {{ imm('LR11', m) }}
    SET LR14 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.mwidth }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
query:
{% if k <= 128 %}
    SET LR9 LR6 ; SET LR8 LR7 ;;
    {{ chunk(true, 'H') }}
{% else %}
    SET LR9 LR6 ; SET LR8 LR7 ; SET LR12 {{ cr.chunks }} ;;
    BEQ LR12 CR1 first_tail ;;
    {{ chunk(true, 'L') }}
    DEC LR12 1 ;;
more:
    BEQ LR12 CR1 last ;;
    {{ chunk(false, 'L') }}
    DEC LR12 1 ; B more ;;
first_tail:
    {{ chunk(true, 'H') }}
    B query_done ;;
last:
    {{ chunk(false, 'H') }}
{% endif %}
query_done:
    ADD LR6 LR6 {{ cr.astride }} ; DEC LR11 1 ; INC.MODP2 LR14 CR1 7 ;;
    BEQ LR14 CR0 full ;;
    BNE LR11 CR0 query ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mwidth }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; B head_done ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mwidth }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; BEQ LR11 CR0 head_done ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.mwidth }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; B query ;;
head_done:
    ADD LR7 LR7 {{ cr.headstride }} ; DEC LR10 1 ; BNE LR10 CR1 head ;;
    ADD LR2 LR2 {{ cr.chunks }} ; DEC LR5 1 ; BNE LR5 CR1 column ;;
    ADD LR1 LR1 {{ cr.groupa }} ; ADD LR2 LR2 {{ cr.groupb_tail }} ; DEC LR4 1 ; BNE LR4 CR1 group ;;
    HALT ;;
