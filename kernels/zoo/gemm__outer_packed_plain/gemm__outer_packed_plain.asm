{% set f = cr.cuts ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro imm(reg, value) %}
    SET {{ reg }} CR0 ;;
    {% for bit in range(value.bit_length() - 1, -1, -1) %}
    {% if not loop.first %}ADD {{ reg }} {{ reg }} {{ reg }} ;;{% endif %}
    {% if (value // 2**bit) % 2 %}INC {{ reg }} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    DEC LR5 1 ;;
    {{ imm('LR15', in0_d0) }}
batch:
    {{ imm('LR14', in0_d1) }}
row:
    SET LR7 CR0 ; {{ imm('LR13', (n + 127) // 128) }}
tile:
    LD.MULT R0 LR7 {{ cr.w }} ;;
    INC LR7 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ; SET LR9 LR8 ;;
    SUB LR9 LR9 {{ cr.pitch }} ; SET LR6 CR0 ;;
    {% if in0_d0 < 256 %}DEC LR6 {{ in0_d0 }} ;;{% endif %}
    LD.MULT.CYCLIC LR7 {{ cr.w }} LR0 ;;
    {% macro chunk(count) %}
    LD.MULT R0 LR9 {{ cr.in0 }} ; ADD LR9 LR9 {{ cr.pitch }} ; SET LR3 LR6 ;;
    {% if in0_d0 > 1 %}ADD LR3 LR3 LR15 ; DEC LR3 1 ;;{% endif %}
    {% for i in range(count) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR7 {{ cr.w }} LR0 ; INC LR7 1 {% if in0_d0 < 256 %}; INC LR3 {{ in0_d0 }}{% endif %} ;;
    {% endfor %}
    {% endmacro %}
    {% if 0 < k // 32 <= 12 %}
    {% for i in range(k // 32) %}{{ chunk(32) }}{% endfor %}
    {% elif k // 32 %}
    {{ imm('LR11', k // 32) }}
chunk_loop:
    {{ chunk(32) }}
    DEC LR11 1 ; BNE LR11 CR1 chunk_loop ;;
    {% endif %}
    {% if k % 32 %}{{ chunk(k % 32) }}{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ f }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR13 1 ; BNE LR13 CR1 tile ;;
    {{ imm('LR1', ((k + 31) // 32) * ((in0_d0 * 32 + 127) // 128)) }}
    ADD LR8 LR8 LR1 ; DEC LR14 1 ; BNE LR14 CR1 row ;;
    DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;
