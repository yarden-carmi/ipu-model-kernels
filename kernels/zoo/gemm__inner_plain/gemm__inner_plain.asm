{% set ds = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro prefetch() %}LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1{% endmacro %}
{% if s0_n % 128 == 0 %}
{% macro lanes(label, limit, again='') %}
    SET LR6 {{cr.minusone}} ; LD.MULT R0 LR5 {{cr.in0}} ; INC LR5 1 ;;
{{label}}:
{% for digit in range(2) %}
    MULT.RC.VE LR0 LR6 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; {{prefetch()}} {% if loop.first %}; INC LR6 1{% endif %} ;;
{% endfor %}
    MULT.RC.VE LR0 LR6 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; {{prefetch()}} ; BLT.S LR6 {{limit}} {{label}} ;;
    {{again}}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 {{cr.minusone}} ; SET LR2 {{cr.minusone}} ;;
    SET LR3 {{cr.minusone}} ; SET LR10 {{lr.batches}} ;;
batch:
    SET LR9 {{lr.positions}} ;;
position:
    SET LR4 {{cr.minusone}} ; SET LR8 {{cr.tiles}} ;;
tile:
    SET LR5 LR1 ; LD.MULT R0 LR4 {{cr.w}} ; INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; SET LR7 {{cr.chunks}}.L ; {{prefetch()}} ;;
{% for digit in range(2) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; ACC.ADD ; {{prefetch()}} ;;
{% endfor %}
{% if s0_k >= 128 %}
chunk:
    {{lanes('lane', cr.last_lane ~ '.L', 'DEC LR7 1 ; BNE LR7 CR1 chunk ;;')}}
{% endif %}
{% if s0_k % 128 %}
    {{lanes('tail_lane', cr.last_tail ~ '.L')}}
{% endif %}
    LD.MULT R0 LR2 {{cr.in1}} ; INC LR2 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{cr.qf_in1}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR3 ; DEC LR8 1 ; INC LR3 1 ; BNE LR8 CR1 tile ;;
    SET LR1 LR5 ; DEC LR9 1 ; BNE LR9 CR1 position ;;
{% if out0_d1 % 256 %}
    SET LR7 {{cr.out_skip}} ; MULT.VE LR0 CR0 0 LR0 {{ds}} {{cr.qf_in1}}.L ; ACC.ADD.FIRST ;;
padding:
    ACTIVATE.QUANTIZE identity {{cr.full}}.H {{cr.qf_out0}}.L {{cr.out0}} LR3 ; INC LR3 1 ; DEC LR7 1 ; BNE LR7 CR1 padding ;;
{% endif %}
    DEC LR10 1 ; BNE LR10 CR1 batch ;;
{% else %}
{% set one = cr.chunks ~ '.H' %}
{% macro clear() %}MULT.VE LR0 CR0 0 LR0 {{ds}} {{qi}} ; ACC.ADD.FIRST ; SET LR13 CR0 ;;{% endmacro %}
{% macro store(size) %}INC LR3 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{size}} {{cr.qf_out0}}.L {{cr.out0}} LR3 ;;{% endmacro %}
{% macro dot_chunk(branch='') %}
    INC LR5 1 ; LD.MULT R0 LR5 {{cr.in0}} ;;
{% for digit in range(3) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{qi}} ; AGG.SUM LR13 {{ds}} ; {{prefetch()}} {% if loop.last %}{{branch}}{% endif %} ;;
{% endfor %}
{% endmacro %}
    SET LR1 {{cr.minusone}} ; SET LR2 {{cr.minusone}} ; SET LR3 {{cr.minusone}} ;;
    SET LR10 {{lr.batches}} ;;
packed_batch:
    {{clear()}}
    SET LR9 {{lr.positions}} ;;
packed_position:
    SET LR4 {{cr.minusone}} ; SET LR8 {{cr.tiles}} ;;
    {{prefetch()}} ;;
residual_row:
    INC LR2 1 ; LD.MULT R1 LR2 {{cr.in1}} ; SET LR6 {{cr.last_lane}}.L ;;
    INC LR6 1 ;;
channel:
    MULT.EE LR6 CR1 0 LR0 {{ds}} {{cr.qf_in1}}.L ; AGG.SUM LR13 {{one}} ; SET LR5 LR1 ; SET LR7 {{cr.chunks}}.L ;;
{% for digit in range(3) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ds}} {{qi}} ; AGG.SUM LR13 {{one}} ; {{prefetch()}} ;;
{% endfor %}
{% if s0_k >= 128 %}
packed_chunk:
    {{dot_chunk('; DEC LR7 1 ; BNE LR7 CR1 packed_chunk')}}
{% endif %}
{% if s0_k % 128 %}
    {{dot_chunk()}}
{% endif %}
    INC LR13 1 ; BNE LR13 {{cr.last_lane}}.L channel_done ;;
    {{store(ds)}}
    {{clear()}}
channel_done:
    DEC LR8 1 ; BEQ LR8 CR1 position_done ;;
    INC LR6 1 ; BEQ LR6 {{cr.last_tail}}.H residual_row ;;
    B channel ;;
position_done:
    SET LR1 LR5 ; DEC LR9 1 ; BNE LR9 CR1 packed_position ;;
{% if out0_d1 * out0_d2 % 128 %}
    {{store(cr.last_lane ~ '.H')}}
{% endif %}
{% if (out0_d1 + 255) // 256 * 256 * out0_d2 // 128 > (out0_d1 * out0_d2 + 127) // 128 %}
    SET LR7 {{cr.out_skip}} ;;
packed_padding:
    ACTIVATE.QUANTIZE identity {{cr.full}}.H {{cr.qf_out0}}.L {{cr.out0}} LR3 ; INC LR3 1 ; DEC LR7 1 ; BNE LR7 CR1 packed_padding ;;
{% endif %}
    DEC LR10 1 ; BNE LR10 CR1 packed_batch ;;
{% endif %}
    HALT ;;
