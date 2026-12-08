{% set q = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set w = cr.scratch_qf ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set one = cr.full ~ '.H' %}
{% set chunks = (n + 127) // 128 %}
{% set stride = (out0_d2 + 127) // 128 %}
{% macro lut(table) %}
    SET LR6 CR0 ;;
    DEC LR6 1 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ table }} LR6 ; INC LR6 1 ;;
{% endfor %}
{% endmacro %}
{% macro imm(reg, value) %}
    SET {{ reg }} CR0 ;;
{% for i in range(value // 128) %}
    INC {{ reg }} 128 ;;
{% endfor %}
{% if value % 128 %}
    INC {{ reg }} {{ value % 128 }} ;;
{% endif %}
{% endmacro %}
{% macro scalar_exp(lane, stream=false, column=false) %}
    MULT.EE {{ lane }} {{ cr.log_hi }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST {% if column %}; INC LR3 1{% endif %} ;;
    MULT.EE LR13 {{ cr.log_hi }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB ;;
    MULT.EE {{ lane }} {{ cr.log_lo }} 0 LR0 {{ full }} {{ q }} ; ACC.SUB {% if stream %}; INC LR11 {{ chunks }} ; LD.MULT R0 LR11 {{ cr.in0 }}{% endif %} ;;
    MULT.EE LR13 {{ cr.log_lo }} 0 LR0 {{ full }} {{ q }} ; ACC.ADD ; ACTIVATE.QUANTIZE exp2 {{ one }} {{ w }} {{ cr.tmp }} LR3 {% if stream %}; INC LR7 1 ; LD.MULT R1 LR7 {{ cr.tmp }} ; BLT.S LR7 LR4 column_exp{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ;;
{{ lut(cr.lut_exp2) }}
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 {{ full }} {{ q }} {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.tmp }} ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ;;
{{ imm('LR6',124) }}
tiny:
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ q }} ; ACC.SUB ; DEC LR6 1 ; BNE LR6 CR1 tiny ;;
{{ imm('LR7',7) }}
    ACTIVATE.QUANTIZE exp2 {{ one }} {{ w }} {{ cr.tmp }} LR7 ;;
{{ imm('LR13',128) }}
    SET LR1 CR0 ; SET LR14 CR0 ;;
    SET LR12 CR0 ;;
tile:
    SET LR5 CR0 ; SET LR10 LR1 ;;
row:
    SET LR8 LR1 ;;
{% for i in range(chunks) %}
{% set ds = cr.tail ~ '.L' if loop.last else full %}
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; AGG.MAX{% if loop.first %}.FIRST{% endif %} LR0 {{ ds }} ; INC LR8 1 ;;
{% endfor %}
    SET LR7 LR5 ;;
    ACTIVATE.QUANTIZE identity {{ one }} {{ q }} {{ cr.tmp }} LR7 ; INC LR7 144 ;;
    LD.MULT R1 LR7 {{ cr.tmp }} ;;
{{ imm('LR3',272) }}
{{ lut(cr.lut_exp2) }}
    SET LR8 CR0 ;;
chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR2 CR0 ;;
    ADD LR6 LR8 LR13 ;;
    BGE.S {{ cr.n }} LR6 exponent ;;
    SET LR6 {{ cr.n }} ;;
exponent:
{% if n <= 32 %}
{% for i in range(n) %}
{{ scalar_exp('LR2') }}
    INC LR3 1 ; INC LR2 1 ; INC LR8 1 ;;
{% endfor %}
{% else %}
{{ scalar_exp('LR2') }}
    INC LR3 1 ; INC LR2 1 ; INC LR8 1 ;;
    BLT.S LR8 LR6 exponent ;;
{% endif %}
    INC LR1 1 ; BLT.S LR6 {{ cr.n }} chunk ;;
{{ lut(cr.lut_reciprocal) }}
{{ imm('LR11',272) }}
    SUB LR8 LR3 CR1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ q }} ; ACC.ADD.FIRST ; LD.MULT R0 LR11 {{ cr.tmp }} ; BGE.S LR11 LR8 sum_last ;;
    DEC LR8 1 ;;
sum:
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ w }} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.tmp }} ; BLT.S LR11 LR8 sum ;;
sum_last:
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ w }} ; ACC.ADD ;;
    SET LR7 LR5 ;;
    ACTIVATE.QUANTIZE reciprocal {{ one }} {{ w }} {{ cr.tmp }} LR7 ; INC LR7 16 ;;
    INC LR5 1 ; INC LR12 1 ;;
    BGE.S LR12 {{ cr.out0_d2 }} transpose ;;
    BLT.S LR5 LR13 row ;;
transpose:
{{ lut(cr.lut_exp2) }}
    SET LR8 LR14 ; SET LR6 CR0 ; SET LR9 CR0 ;;
column:
    SET LR11 LR10 ; SET LR4 LR5 ;;
    INC LR4 143 ;;
{{ imm('LR7',144) }}
{{ imm('LR3',271) }}
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    LD.MULT R1 LR7 {{ cr.tmp }} ; BGE.S LR7 LR4 column_last ;;
    DEC LR4 1 ;;
column_exp:
{{ scalar_exp('LR9', true, true) }}
column_last:
{{ scalar_exp('LR9', false, true) }}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 LR5 ;;
    INC LR4 15 ;;
{{ imm('LR11',272) }}
{{ imm('LR7',16) }}
    LD.MULT.CYCLIC LR11 {{ cr.tmp }} LR0 ;;
    LD.MULT R1 LR7 {{ cr.tmp }} ;;
{% macro gather(step) %}
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ w }} ; ACC.RESHAPE LRD0 LRD2 7 {% if step %}; ADDBI LRD2 1{% endif %} ;;
{% endmacro %}
{{ gather(false) }}
    BGE.S LR7 LR4 store ;;
gather_loop:
    INC LR11 1 ; LD.MULT.CYCLIC LR11 {{ cr.tmp }} LR0 ;;
    INC LR7 1 ; LD.MULT R1 LR7 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ full }} {{ w }} ; ACC.RESHAPE LRD0 LRD2 7 ; ADDBI LRD2 1 ; BLT.S LR7 LR4 gather_loop ;;
store:
    SET LR7 CR0 ;;
    INC LR7 7 ; LD.MULT R0 LR7 {{ cr.tmp }} ;;
    BLT.S LR5 LR13 store_tail ;;
{% macro write(ds) %}
    MULT.EE LR0 CR1 0 LR0 {{ full }} {{ w }} ; ACC.SUB ; ACTIVATE.QUANTIZE {{ 'relu' if act_out0 | default('identity') == 'identity' else act_out0 }} {{ ds }} {{ qo }} {{ cr.out0 }} LR14 ;;
{% endmacro %}
{{ write(full) }}
    BEQ LR0 CR0 advance ;;
store_tail:
{{ write(cr.tail ~ '.H') }}
advance:
    INC LR14 {{ stride }} ; INC LR6 1 ; INC LR9 1 ;;
    BGE.S LR6 {{ cr.n }} tile_done ;;
    BLT.S LR9 LR13 column ;;
    SET LR9 CR0 ; INC LR10 1 ; BEQ LR0 CR0 column ;;
tile_done:
    BGE.S LR1 LR15 finish ;;
    BGE.S LR12 {{ cr.out0_d2 }} next_plane ;;
    SET LR14 LR8 ;;
    INC LR14 1 ; BEQ LR0 CR0 tile ;;
next_plane:
    DEC LR14 {{ stride - 1 }} ; SET LR12 CR0 ; BEQ LR0 CR0 tile ;;
finish:
    HALT ;;
