{# Both tensors have the same row-major channel-lane layout. #}
{% set chunks = (in0_d2 + 127) // 128 %}
{% macro row(ds, extra='') %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.in0}} ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; {{extra}} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    SET LR4 CR0 ; DEC LR2 1 ;;
rows:
{% if chunks > 1 and chunks <= 33 %}
{% for i in range(chunks - 1) %}
    {{row(cr.full_ds)}}
{% endfor %}
{% elif chunks > 33 %}
    SET LR6 CR0 ;;
chunks:
    {{row(cr.full_ds, 'INC LR6 1 ; BLT.S LR6 ' ~ cr.chunk_bound ~ ' chunks')}}
{% endif %}
    {{row(cr.tail_ds, 'INC LR4 1 ; BLT.S LR4 ' ~ cr.row_last ~ ' rows')}}
    HALT ;;
