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
    DEC LR2 1 ;;
    {{ imm('LR3', in0_d0 * in0_d1) }}
head:
    {{ imm('LR4', n) }}
    SET LR5 CR0 ;;
column:
    SET LR6 LR1 ;
    {{ imm('LR7', m) }}
tile:
    SET LR8 CR0 ;;
row:
    SET LR9 LR5 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR10 1 ;;
    LD.MULT R0 LR6 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR10 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR8 {{ cr.one }}.L ; INC LR9 1 ; INC LR10 1 ;;
    {{ imm('LR12', k - 1) }}
    BEQ LR12 CR0 row_done ;;
    LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ;;
    BEQ LR12 CR1 klast ;;
    DEC LR12 1 ;;
kloop:
    MULT.RC.VE LR0 LR10 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.one }}.L ; LD.MULT.CYCLIC LR9 {{ cr.in1 }} LR0 ; INC LR9 1 ; INC LR10 1 ; DEC LR12 1 ; BNE LR12 CR1 kloop ;;
klast:
    MULT.RC.VE LR0 LR10 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM LR8 {{ cr.one }}.L ; INC LR10 1 ;;
row_done:
    INC LR6 {{ (k + 127) // 128 }} ; INC LR8 1 ; DEC LR7 1 ;;
    BEQ LR7 CR0 last_tile ;;
    BLT.S LR8 {{ cr.fullcount }} row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mtail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    {{ imm('LR13', k * ((in1_d0 + 127) // 128)) }}
    ADD LR5 LR5 LR13 ; DEC LR4 1 ; BNE LR4 CR1 column ;;
    {{ imm('LR13', m * ((k + 127) // 128)) }}
    ADD LR1 LR1 LR13 ; DEC LR3 1 ; BNE LR3 CR1 head ;;
    HALT ;;
