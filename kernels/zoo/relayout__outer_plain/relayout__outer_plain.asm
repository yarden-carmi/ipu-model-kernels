{% if in0_d3 == 128 and in0_d1 <= 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR11 125 ; SET LR13 CR0 ;;
    DEC LR13 1 ;;
fast_batch:
    SET LR4 CR0 ; SET LR5 CR0 ;;
fast_channel:
    SET LR6 LR2 ; SET LR9 CR0 ; SET LR7 CR0 ;;
    DEC LR7 1 ; DEC LR6 1 ;;
    LD.MULT R0 LR6 {{cr.in0}} ; INC LR6 1 ;;
fast_pixels:
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; LD.MULT R0 LR6 {{cr.in0}} ; INC LR6 1 ; INC LR7 1 ; BLT.S LR7 LR11 fast_pixels ;;
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR7 1 ; BLT.S LR9 {{cr.group_limit}} fast_next_row ;;
    ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
    INC LR4 1 ; INC LR5 1 ;;
    BLT.S LR5 {{cr.channel_limit}} fast_channel ;;
    ADD LR2 LR2 {{cr.batch_step}} ; INC LR10 1 ; BLT.S LR10 {{cr.batch_limit}} fast_batch ;;
    HALT ;;
fast_next_row:
    ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; LD.MULT R0 LR6 {{cr.in0}} ; INC LR6 1 ; SET LR7 LR13 ;;
    INC LR9 1 ; BEQ CR0 CR0 fast_pixels ;;
{% else %}
{% set pack = [in0_d2, [1, 128 // in0_d3]|max]|min %}
{% macro gather(name, limit, ds, count) %}
    SET LR7 CR0 ;;
    DEC LR7 1 ;;
    LD.MULT R0 LR6 {{cr.in0}} ; ADD LR6 LR6 {{cr.chunks}} ;;
{% if count > 1 and count <= 16 %}
{% for i in range(count - 1) %}
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; LD.MULT R0 LR6 {{cr.in0}} ; ADD LR6 LR6 {{cr.chunks}} ; INC LR7 1 ;;
{% endfor %}
{% elif count > 1 %}
{{name}}:
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; LD.MULT R0 LR6 {{cr.in0}} ; ADD LR6 LR6 {{cr.chunks}} ; INC LR7 1 ; BLT.S LR7 {{limit}} {{name}} ;;
{% endif %}
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE identity {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endmacro %}
{% macro group(name, length, rowslimit, partlimit, partds) %}
{% if length // 128 > 0 %}
    SET LR9 CR0 ;;
{{name}}_rows:
    {{gather(name ~ '_pixels', 'LR11', cr.full, 128)}}
    INC LR9 1 ; BLT.S LR9 {{rowslimit}} {{name}}_rows ;;
{% endif %}
{% if length % 128 > 0 %}
    {{gather(name ~ '_partial', partlimit, partds, length % 128)}}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR11 125 ;;
batch:
    SET LR3 LR2 ; SET LR4 CR0 ; SET LR5 CR0 ;;
channel:
    SUB LR6 LR3 {{cr.chunks}} ;;
{% if in0_d2 // pack > 0 %}
    SET LR8 CR0 ;;
groups:
    {{group('full', pack * in0_d3, lr.rows_limit, lr.partial_limit, cr.partial_ds)}}
    INC LR8 1 ; BLT.S LR8 {{cr.group_limit}} groups ;;
{% endif %}
{% if in0_d2 % pack > 0 %}
    {{group('tail', (in0_d2 % pack) * in0_d3, lr.tail_rows_limit, lr.tail_partial_limit, cr.tail_partial_ds)}}
{% if (pack * in0_d3 + 127) // 128 > ((in0_d2 % pack) * in0_d3 + 127) // 128 %}
    SET LR9 CR0 ;;
pad_rows:
    ACTIVATE.QUANTIZE identity CR0.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; INC LR9 1 ; BLT.S LR9 {{cr.pad_limit}} pad_rows ;;
{% endif %}
{% endif %}
    INC.MODP2 LR4 CR1 7 ; INC LR5 1 ;;
    BNE LR4 CR0 no_chunk ;;
    INC LR3 1 ;;
no_chunk:
    BLT.S LR5 {{cr.channel_limit}} channel ;;
    ADD LR2 LR2 {{cr.batch_step}} ; INC LR10 1 ; BLT.S LR10 {{cr.batch_limit}} batch ;;
    HALT ;;
{% endif %}
