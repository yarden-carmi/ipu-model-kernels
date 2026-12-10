{# K-vector dot path: reduce directly from the handed input rows.  The
   output is a contiguous reshape, so a lane advances one D-wide block
   of the linear result, wrapping to the next token every N/D blocks. #}
{% set f = cr.full ~ '.L' %}
{% set q = cr.qf_in0 ~ '.L' %}
{% set tail = (out0_d2 - 1) % 128 + 1 %}
{% set mixed = out0_d2 > 128 and tail != 128 %}
{% set multi_dot = tail >= 2 * out0_d1 %}
{% macro number(reg, value) %}
    SET {{ reg }} CR0 ;;
{% for i in range(value.bit_length()-1,-1,-1) %}
{% if not loop.first %}    ADD {{ reg }} {{ reg }} {{ reg }} ;;{% endif %}
{% if (value // 2**i) % 2 %}    INC {{ reg }} 1 ;;{% endif %}
{% endfor %}
{% endmacro %}
{% macro add_number(reg, value) %}
{% if value %}
{% if value <= 128 %}
    INC {{ reg }} {{ value }} ;;
{% else %}
    {{ number('LR14', value) }}
    ADD {{ reg }} {{ reg }} LR14 ;;
{% endif %}
{% endif %}
{% endmacro %}
{% macro next_row(size) %}
    {{ add_number('LR1', size // out0_d1 * ((k + 127) // 128)) }}
    {{ add_number('LR2', size % out0_d1 * ((k + 127) // 128 + 1)) }}
{% endmacro %}
{% macro dot() %}MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR5 {{ f }}{% endmacro %}
    SET LR0 CR0 ; SET LR9 CR0 ; SET LR13 CR0 ;;
channel:
    SET LR1 CR0 ; SET LR2 LR13 ; SET LR6 LR9 ;;
head:
    SET LR11 {{ cr.tiles }} ;;
tile:
    SET LR12 CR0 ; SET LR7 CR0 ;;
    INC LR7 {{ tail }} ;;
{% if mixed %}
    BEQ LR11 CR1 clear ;;
    SET LR7 CR0 ;;
    INC LR7 128 ;;
{% endif %}
clear:
    MULT.EE LR0 CR0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; SUB LR15 LR7 {{ cr.out0_d1 }} ;;
{% if multi_dot %}
    SUB LR15 LR15 {{ cr.out0_d1 }} ;;
    SUB LR15 LR15 {{ cr.out0_d1 }} ;;
{% endif %}
chunk:
    ADD LR3 LR1 LR12 ; ADD LR4 LR2 LR12 ; ADD LR8 LR13 LR12 ;;
    ADD LR8 LR8 {{ cr.group_rows }} ; SET LR10 CR0 ;;
residue:
    LD.MULT R0 LR4 {{ cr.w }} ; SET LR5 LR10 ; SET LR14 LR3 ;;
{% if bias %}
    BEQ LR12 {{ cr.chunks }} bias_lane ;;
{% endif %}
{% if multi_dot %}
    LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR0 ; SUB LR5 LR5 {{ cr.out0_d1 }} ;;
{% else %}
    LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR0 ; BLT.S LR5 LR15 dot_setup ;;
    B single_dot ;;
dot_setup:
    SUB LR5 LR5 {{ cr.out0_d1 }} ; SUB LR15 LR15 {{ cr.out0_d1 }} ;;
    SUB LR15 LR15 {{ cr.out0_d1 }} ;;
{% endif %}
dot_loop:
    {{ dot() }} ; LD.MULT.CYCLIC LR14 {{ cr.in0 }} LR0 ; ADD LR14 LR14 {{ cr.chunks }} ; ADD LR5 LR5 {{ cr.out0_d1 }} ; BLT.S LR5 LR15 dot_loop ;;
{% if not multi_dot %}
    ADD LR15 LR15 {{ cr.out0_d1 }} ;;
    ADD LR15 LR15 {{ cr.out0_d1 }} ;;
{% endif %}
    {{ dot() }} ; ADD LR5 LR5 {{ cr.out0_d1 }} ; B residue_done ;;
{% if not multi_dot %}
single_dot:
    {{ dot() }} ; {% if bias %}B residue_done ;{% endif %} ;;
{% endif %}
{% if bias %}
bias_lane:
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR5 {{ f }} ;;
    ADD LR5 LR5 {{ cr.out0_d1 }} ;;
    BLT.S LR5 LR7 bias_lane ;;
{% endif %}
residue_done:
    ADD LR4 LR4 {{ cr.passes }} ; INC LR10 1 ;;
    BNE LR4 LR8 residue_nowrap ;;
    ADD LR4 LR13 LR12 ; ADD LR3 LR3 {{ cr.chunks }} ;;
residue_nowrap:
    BLT.S LR10 {{ cr.out0_d1 }} more_residues ;;
    B pass_done ;;
more_residues:
    BLT.S LR10 LR7 residue ;;
pass_done:
    INC LR12 1 ;;
    BLT.S LR12 {{ cr.passes if bias else cr.chunks }} chunk ;;
{% if mixed %}
    BEQ LR11 CR1 tail_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ f }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    {{ next_row(128) }}
    B stored ;;
tail_store:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 ;;
    {{ next_row(tail) }}
stored:
    ADD LR8 LR13 {{ cr.group_rows }} ;;
    BLT.S LR2 LR8 next_tile ;;
    SUB LR2 LR2 {{ cr.group_rows }} ; ADD LR1 LR1 {{ cr.chunks }} ;;
next_tile:
    INC LR6 1 ; DEC LR11 1 ; BNE LR11 CR1 tile ;;
    ADD LR6 LR6 {{ cr.head_gap }} ;;
    BLT.S LR6 {{ cr.output_rows }} head ;;
    ADD LR9 LR9 {{ cr.tiles }} ; ADD LR13 LR13 {{ cr.group_rows }} ; BLT.S LR9 {{ cr.head_gap }} channel ;;
    HALT ;;
