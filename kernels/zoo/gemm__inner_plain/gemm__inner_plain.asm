{% set chunks = (in0_d2 + 127) // 128 %}
{% set aligned = in1_d1 * in1_d2 % 128 == 0 and s0_m // 128 <= 255 %}
{% set step = s0_m % 128 %}
{% set pipelined = aligned and step == 0 %}
{% set full = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro integer(reg, value) %}
    SET {{reg}} CR0 ;;
{% for bit in range(value.bit_length()-1, -1, -1) %}
{% if not loop.first %} ADD {{reg}} {{reg}} {{reg}} ;; {% endif %}
{% if (value // (2**bit)) % 2 %} INC {{reg}} 1 ;; {% endif %}
{% endfor %}
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR6 ; INC LR6 1 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
{% endmacro %}
{% macro residual() %}
    MULT.EE LR13 CR1 0 LR0 {{full}} {{cr.qf_in1}}.L ; AGG.SUM LR7 {{cr.one}}.L
{%- endmacro %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR7 1 ; DEC LR6 1 ; SET LR15 {{cr.slot}} ;;
    DEC LR15 1 ;;
    DEC LR4 1 ;;
{% for i in range(1, chunks) %}
    ADD LR{{i}} LR{{i-1}} {{cr.slot}} ;;
{% endfor %}
batch:
{{ integer('LR9', out0_d1) }}
position:
{% for i in range(chunks) %}
    LD.MULT.CYCLIC LR4 {{cr.in0}} LR{{i}} ; INC LR4 1 ;;
{% endfor %}
{{ integer('LR8', s0_n) }}
    SET LR5 CR0 ; SET LR12 LR11 ;;
    DEC LR5 1 ;;
{% if aligned %}
    SET LR13 LR11 ; SET LR14 CR0 ;;
position_div:
    BLT.S LR13 {{cr.slot}} {{ 'load_bias' if pipelined else 'channel' }} ;;
    DEC LR13 128 ; INC LR14 1 ; B position_div ;;
{% endif %}
{% if pipelined %}
load_bias:
{% else %}
channel:
{% endif %}
{% if not aligned %}
    SET LR13 LR12 ; SET LR14 CR0 ;;
res_batch:
    BLT.S LR13 {{cr.batch_size}} res_div ;;
    SUB LR13 LR13 {{cr.batch_size}} ; ADD LR14 LR14 {{cr.batch_rows}} ; B res_batch ;;
res_div:
    BLT.S LR13 {{cr.slot}} dot ;;
    DEC LR13 128 ; INC LR14 1 ; B res_div ;;
dot:
{% endif %}
    LD.MULT R0 LR5 {{cr.w}} ; INC LR5 1 ;;
{% if pipelined %}
channel:
{% endif %}
    MULT.EE LR0 CR1 0 LR0 {{full}} {{qi}} ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR7 1 ; LD.MULT R0 LR5 {{cr.w}} ; INC LR5 1 ;;
{% for i in range(chunks) %}
    MULT.RC.VV LR{{i}} R0 0 LR0 {{full}} {{qi}} ; AGG.SUM LR7 {{full}} {% if loop.last %}; LD.MULT R0 LR14 {{cr.in1}}{% if pipelined %} ; DEC LR8 1 ; BEQ LR8 CR1 last_channel{% endif %}{% else %}; LD.MULT R0 LR5 {{cr.w}} ; INC LR5 1{% endif %} ;;
{% endfor %}
{% if pipelined %}
    {{ residual() }} ; LD.MULT R0 LR5 {{cr.w}} ; INC LR5 1 ; INC LR14 {{s0_m // 128}} ; BLT.S LR7 LR15 channel ;;
{{ store(cr.full) }}
    B channel ;;
last_channel:
    {{ residual() }} ; BLT.S LR7 LR15 next_position ;;
{{ store(cr.full) }}
{% else %}
    {{ residual() }} ; DEC LR8 1 ; BNE LR7 LR15 row_pending ;;
{{ store(cr.full) }}
row_pending:
    BEQ LR8 CR0 next_position ;;
{% if aligned %}
{% if s0_m // 128 %}
    INC LR14 {{s0_m // 128}} ;;
{% endif %}
{% if step %}
    INC LR13 {{step}} ;;
    BLT.S LR13 {{cr.slot}} channel ;;
    DEC LR13 128 ; INC LR14 1 ;;
{% endif %}
{% else %}
    ADD LR12 LR12 {{cr.s0_m}} ;;
{% endif %}
    B channel ;;
{% endif %}
next_position:
    INC LR11 {{in0_d0}} ; DEC LR9 1 ;;
    BNE LR9 CR0 position ;;
{% if (out0_d1 * out0_d2) % 128 %}
{{ store(cr.tail) }}
{% endif %}
    INC LR10 1 ;;
    SET LR11 LR10 ;;
{{ integer('LR12', out0_d0) }}
    BNE LR10 LR12 batch ;;
    HALT ;;
