{# Pack eight 16-lane rows in each output row, loading ahead. #}
{% if in0_d1 == 16 and in0_d2 % 8 == 0 %}
{% macro packed_slot(last) %}
    SET LR4 {{cr.indices_lo}} ; SET LR5 {{cr.indices_hi}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD4 LRD6 0 ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD4 LRD6 0 ; ADDBI LRD4 8 ; ADDBI LRD6 8 ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.in0}} ;;
{% if not last %}
    ADDBI LRD6 8 ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR10 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
packed:
    SET LR6 {{cr.indices_lo}} ; SET LR7 {{cr.indices_hi}} ;;
{% for i in range(8) %}
{{ packed_slot(loop.last) }}
{% endfor %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR10 1 ; BLT.S LR10 {{cr.pack_count}} packed ;;
    HALT ;;
{% else %}
{# General channel widths: read each row in place and pack its elements. #}
{% macro chunk(count, label) %}
    LD.MULT R0 LR1 {{cr.in0}} ; SET LR8 CR0 ;;
    INC LR1 1 ;;
{{label}}_lane:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; ADDB LRD4 LR8 ;;
    ADDB LRD6 LR9 ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD4 LRD6 7 ; INC LR8 1 ; INC LR9 1 ;;
    BLT.S LR9 {{cr.full_count}} {{label}}_nostore ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR9 CR0 ;;
{{label}}_nostore:
    BLT.S LR8 {{count}} {{label}}_lane ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR9 CR0 ; SET LR10 CR0 ;;
batch:
    SET LR11 CR0 ;;
row:
{% if in0_d1 >= 128 %}
    SET LR12 CR0 ;;
chunks:
{{ chunk(cr.full_count, 'full') }}
    INC LR12 1 ;;
    BLT.S LR12 {{cr.chunk_count}} chunks ;;
{% endif %}
{% if in0_d1 % 128 %}
{{ chunk(cr.tail_count, 'tail') }}
{% endif %}
    INC LR11 1 ;;
    BLT.S LR11 {{cr.row_count}} row ;;
{% if (in0_d1 * in0_d2) % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.out_tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR9 CR0 ;;
{% endif %}
    INC LR10 1 ;;
    BLT.S LR10 {{cr.batch_count}} batch ;;
    HALT ;;
{% endif %}
