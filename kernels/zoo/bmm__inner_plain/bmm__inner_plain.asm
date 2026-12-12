{% macro imm(reg, value) %}
    SET {{ reg }} CR0 ;;
    {% for bit in range(16) %}
        {% if value >= (2 ** (15-bit)) %}
            {% if bit and value >= (2 ** (16-bit)) %} ADD {{ reg }} {{ reg }} {{ reg }} ;; {% endif %}
            {% if (value // (2 ** (15-bit))) % 2 %} INC {{ reg }} 1 ;; {% endif %}
        {% endif %}
    {% endfor %}
{% endmacro %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR3 1 ;
    {{ imm('LR4', b) }}
head:
    {{ imm('LR6', m) }}
row:
    SET LR7 CR0 ;
    {{ imm('LR8', (n + 127) // 128) }}
tile:
    SET LR9 LR1 ; ADD LR10 LR2 LR7 ; SET LR14 CR0 ;;
    {{ imm('LR12', k) }}
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR14 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; DEC LR12 1 ;
    BEQ LR12 CR1 store ;;
kloop:
    INC.MODP2 LR14 CR1 7 ; ADD LR10 LR10 {{ cr.ntiles }} ;;
    BNE LR14 CR0 loaded ;;
    INC LR9 1 ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
loaded:
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR14 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR12 1 ; BNE LR12 CR1 kloop ;;
store:
    DEC LR8 1 ; BEQ LR8 CR1 last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR7 1 ; B tile ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mtail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;
    {{ imm('LR13', (k + 127) // 128) }}
    ADD LR1 LR1 LR13 ; DEC LR6 1 ; BNE LR6 CR1 row ;;
    {{ imm('LR13', k * ((n + 127) // 128)) }}
    ADD LR2 LR2 LR13 ; DEC LR4 1 ; BNE LR4 CR1 head ;;
    HALT ;;
