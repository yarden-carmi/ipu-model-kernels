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
    SET LR8 CR0 ;;
    DEC LR8 1 ;;
    {{ imm('LR3', in0_d0) }}
group:
    {{ imm('LR4', in0_d1) }}
head:
    {{ imm('LR5', m) }}
query:
    SET LR6 CR0 ; SET LR7 LR2 ;;
tile:
    SET LR9 LR1 ; SET LR10 LR7 ; SET LR11 CR0 ;
    LD.MULT R0 LR9 {{ cr.in0 }} ;;
    DEC LR11 1 ;;
    {{ imm('LR12', k) }}
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ;;
{% if k <= 128 %}
    DEC LR12 1 ; BEQ LR12 CR0 single ;;
    MULT.VE LR0 CR0 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
fast:
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ; ADD LR10 LR10 {{ cr.ntiles }} ; INC LR11 1 ; DEC LR12 1 ; BNE LR12 CR1 fast ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR11 1 ; B store ;;
single:
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR11 1 ; B store ;;
{% else %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR10 LR10 {{ cr.ntiles }} ; INC LR11 1 ; DEC LR12 1 ;;
    BEQ LR12 CR0 store ;;
loop:
    BEQ LR11 {{ cr.fullcount }} reload ;;
continue:
    LD.MULT.CYCLIC LR10 {{ cr.in1 }} LR0 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.width }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR10 LR10 {{ cr.ntiles }} ; INC LR11 1 ; DEC LR12 1 ;;
    BNE LR12 CR0 loop ;;
{% endif %}
store:
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.ntiles }} store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR8 1 ; INC LR7 1 ;;
    B next_query ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; INC LR8 1 ; INC LR7 1 ; B tile ;;
next_query:
    ADD LR1 LR1 {{ cr.astride }} ; DEC LR5 1 ; BNE LR5 CR1 query ;;
    DEC LR4 1 ; BNE LR4 CR1 head ;;
    ADD LR2 LR2 {{ cr.bgroup }} ; DEC LR3 1 ; BNE LR3 CR1 group ;;
    HALT ;;
{% if k > 128 %}
reload:
    SET LR11 CR0 ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.in0 }} ;;
    DEC LR11 1 ; B continue ;;
{% endif %}
