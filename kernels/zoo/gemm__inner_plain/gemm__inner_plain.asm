{% set f = cr.cuts ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro imm(reg, value) %}
    SET {{ reg }} CR0 ;;
{% if value < 256 %}{% if value %}    INC {{ reg }} {{ value }} ;;
{% endif %}{% else %}
    INC {{ reg }} {{ value // 256 }} ;;
{% for i in range(8) %}    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% endfor %}{% if value % 256 %}    INC {{ reg }} {{ value % 256 }} ;;
{% endif %}{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    DEC LR5 1 ;;
    {{ imm('LR15', in0_d0) }}
batch:
    SET LR7 CR0 ; {{ imm('LR14', n) }}
channel:
    SET LR9 LR8 ; {{ imm('LR13', (in0_d1 + 127) // 128) }}
tile:
    LD.MULT R0 LR7 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ; SET LR10 CR0 ;;
    {% if in0_d1 % 128 %}
    {% if in0_d1 >= 128 %}BNE LR13 CR1 full_tile ;;
    {{ imm('LR6', in0_d1 % 128) }}
    B tile_setup ;;
full_tile:
    {% endif %}
    {% endif %}
    {{ imm('LR6', 128) }}
tile_setup:
    SET LR4 LR7 ;;
    INC LR4 1 ; {{ imm('LR11', (k + 127) // 128) }}
    SET LR2 LR9 ;;
dot:
    LD.MULT R0 LR4 {{ cr.w }} ;;
    SET LR9 LR2 ; SET LR10 CR0 ; SET LR12 LR6 ;;
    DEC LR10 1 ;;
    LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ;;
    BEQ LR12 CR1 row_last ;;
    DEC LR12 1 ;;
row:
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR10 {{ f }} ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; ADD LR9 LR9 {{ cr.pitch }} ; INC LR10 1 ; DEC LR12 1 ; BNE LR12 CR1 row ;;
row_last:
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR10 {{ f }} ; INC LR10 1 ; INC LR4 1 ; INC LR2 1 ;;
    ADD LR9 LR9 {{ cr.pitch }} ; DEC LR11 1 ; BNE LR11 CR1 dot ;;
    {{ imm('LR1', (k + 127) // 128 - 1) }}
    SUB LR9 LR9 LR1 ;;
    {% if in0_d1 % 128 %}BNE LR13 CR1 store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.cuts }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR13 1 ; B tile_end ;;
store_full:
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ f }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR13 1 ;;
tile_end:
    BNE LR13 CR0 tile ;;
    {% for i in range(((k + 127) // 128 + 1 + 254) // 255) %}INC LR7 {{ [255, (k + 127) // 128 + 1 - i * 255] | min }} ;;
    {% endfor %}
    DEC LR14 1 ; BNE LR14 CR1 channel ;;
    {{ imm('LR1', in0_d1 * ((k + 127) // 128)) }}
    ADD LR8 LR8 LR1 ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;
