{% set pack = [[1,128 // in0_d3] | max, 2 + 126 * ([1,7 // in0_d3] | min)] | min %}
{% set grows = (pack * in0_d3 + 127) // 128 %}
{% set plane_rows = ((in0_d2 + pack - 1) // pack) * grows %}
{% if pack == 2 and in0_d3 == 64 and in0_d2 % 2 == 0 %}
{# Both packed spatial positions are consumed before the input row is replaced. #}
{% macro fastrow(tag, count, ds) %}
    SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR2 1 ; INC LR3 2 ;;
{{ tag }}_pair:
    LD.MULT R0 LR1 {{ cr.in0 }} ; INC LR1 1 ;;
    MULT.EE LR5 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ;;
    MULT.EE LR6 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; INC LR3 2 ; BLT.S LR3 {{ count }} {{ tag }}_pair ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    DEC LR9 1 ; SET LR13 CR0 ;;
fast_plane:
    SET LR11 CR0 ;;
fast_column:
    SET LR1 LR8 ; SET LR5 LR11 ; SET LR6 LR11 ;;
    INC LR6 64 ; SET LR10 CR0 ; DEC LR1 1 ;;
{% if in0_d2 >= 128 %}
fast_chunks:
    {{ fastrow('fast_full', cr.limit128, cr.full_ds) }}
    INC LR10 1 ; BLT.S LR10 {{ cr.chunk_limit }} fast_chunks ;;
{% endif %}
{% if in0_d2 % 128 %}
    {{ fastrow('fast_tail', cr.last_count, cr.out_tail) }}
{% endif %}
    INC LR11 1 ;;
    BLT.S LR11 {{ cr.column_limit }} fast_column ;;
    ADD LR8 LR8 {{ cr.groups }} ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.planes }} fast_plane ;;
    HALT ;;
{% else %}
{% macro row(tag, count, ds) %}
    SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR2 1 ;;
{{ tag }}_element:
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
    MULT.EE LR5 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; INC LR6 1 ; INC LR3 1 ;;
    BLT.S LR6 {{ cr.pack_limit }} {{ tag }}_within ;;
    SET LR6 CR0 ; INC LR7 {{ grows }} ; SET LR5 LR14 ;;
    SET LR1 LR7 ; B {{ tag }}_next ;;
{{ tag }}_within:
{% if in0_d3 // 128 %}    INC LR1 {{ in0_d3 // 128 }} ;;
{% endif %}{% if in0_d3 % 128 %}    INC LR5 {{ in0_d3 % 128 }} ;;
    BLT.S LR5 {{ cr.limit128 }} {{ tag }}_next ;;
    DEC LR5 128 ; INC LR1 1 ;;
{% endif %}{{ tag }}_next:
    BLT.S LR3 {{ count }} {{ tag }}_element ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    DEC LR9 1 ; SET LR13 CR0 ;;
plane:
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR14 CR0 ;;
column:
    ADD LR7 LR8 LR12 ; SET LR5 LR14 ; SET LR6 CR0 ;;
    SET LR1 LR7 ; SET LR10 CR0 ;;
{% if in0_d2 >= 128 %}
chunks:
    {{ row('full', cr.limit128, cr.full_ds) }}
    INC LR10 1 ; BLT.S LR10 {{ cr.chunk_limit }} chunks ;;
{% endif %}
{% if in0_d2 % 128 %}
    {{ row('tail', cr.last_count, cr.out_tail) }}
{% endif %}
    INC LR11 1 ; INC LR14 1 ;;
    BLT.S LR14 {{ cr.limit128 }} col_no_carry ;;
    SET LR14 CR0 ; INC LR12 1 ;;
col_no_carry:
    BLT.S LR11 {{ cr.column_limit }} column ;;
    ADD LR8 LR8 {{ cr.groups }} ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.planes }} plane ;;
    HALT ;;
{% endif %}
