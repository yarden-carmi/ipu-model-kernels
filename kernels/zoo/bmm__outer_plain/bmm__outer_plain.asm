{% macro imm(reg, value) %}
    SET {{ reg }} CR0 ;;
    {% for bit in range(16) %}
        {% if value >= (2 ** (15-bit)) %}
            {% if bit and value >= (2 ** (16-bit)) %} ADD {{ reg }} {{ reg }} {{ reg }} ;; {% endif %}
            {% if (value // (2 ** (15-bit))) % 2 %} INC {{ reg }} 1 ;; {% endif %}
        {% endif %}
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    DEC LR3 1 ;;
    {{ imm('LR4', in0_d0) }}
group:
    {{ imm('LR5', in0_d1) }}
head:
    {{ imm('LR6', n) }}
    SET LR7 CR0 ; SET LR8 CR0 ;;
column:
    SET LR9 CR0 ;;
tile:
    SET LR10 LR1 ; SET LR11 LR2 ;;
    ADD LR10 LR10 LR9 ;;
    ADD LR11 LR11 LR8 ; LD.MULT R0 LR11 {{ cr.in1 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
    {{ imm('LR12', k) }}
    ADD LR10 LR10 {{ cr.astride }} ; ADD LR11 LR11 {{ cr.ntiles }} ; DEC LR12 1 ;;
    BEQ LR12 CR0 single ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR11 {{ cr.in1 }} ;;
    ADD LR10 LR10 {{ cr.astride }} ;;
loop:
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR11 LR11 {{ cr.ntiles }} ; DEC LR12 1 ; BEQ LR12 CR1 store ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR11 {{ cr.in1 }} ; ADD LR10 LR10 {{ cr.astride }} ; B loop ;;
single:
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
store:
    INC LR9 1 ;;
    BLT.S LR9 {{ cr.astride }} full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mtail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    INC LR7 1 ; DEC LR6 1 ; BEQ LR6 CR1 next_head ;;
    BNE LR7 {{ cr.fullcount }} column ;;
    SET LR7 CR0 ; INC LR8 1 ; B column ;;
full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; B tile ;;
next_head:
    ADD LR1 LR1 {{ cr.astride }} ; DEC LR5 1 ; BNE LR5 CR1 head ;;
    {{ imm('LR13', (k - 1) * in0_d1) }}
    SET LR14 CR0 ;;
    BEQ LR13 CR0 group_done ;;
group_step:
    ADD LR14 LR14 {{ cr.astride }} ; DEC LR13 1 ; BNE LR13 CR1 group_step ;;
group_done:
    ADD LR1 LR1 LR14 ; ADD LR2 LR2 {{ cr.bgroup }} ; DEC LR4 1 ; BNE LR4 CR1 group ;;
    HALT ;;
