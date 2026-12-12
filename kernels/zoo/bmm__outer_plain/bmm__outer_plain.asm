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
    SET LR5 CR0 ; SET LR14 CR0 ;
    {{ imm('LR6', m) }}
row:
    SET LR7 CR0 ;
    {{ imm('LR8', (n + 127) // 128) }}
tile:
    ADD LR9 LR1 LR5 ; ADD LR10 LR2 LR7 ; SET LR11 CR0 ;;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR14 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;
    {{ imm('LR12', k - 1) }}
    BEQ LR12 CR0 store ;;
kloop:
{% macro step() %}
    LD.MULT R0 LR9 {{ cr.in0 }} ; INC LR9 {{ (m + 127) // 128 }} ; INC LR10 {{ (n + 127) // 128 }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR14 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR12 1 ;
{% endmacro %}
    {{ step() }} BEQ LR12 CR1 store ;;
    {{ step() }} BNE LR12 CR1 kloop ;;
store:
    DEC LR8 1 ; BEQ LR8 CR1 last ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR7 1 ; B tile ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mtail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR14 1 ; DEC LR6 1 ;;
    BEQ LR6 CR0 head_done ;;
    BLT.S LR14 {{ cr.fullcount }} row ;;
    SET LR14 CR0 ; INC LR5 1 ; B row ;;
head_done:
    {{ imm('LR13', k * ((m + 127) // 128)) }}
    ADD LR1 LR1 LR13 ;
    {{ imm('LR13', k * ((n + 127) // 128)) }}
    ADD LR2 LR2 LR13 ; DEC LR4 1 ; BNE LR4 CR1 head ;;
    HALT ;;
