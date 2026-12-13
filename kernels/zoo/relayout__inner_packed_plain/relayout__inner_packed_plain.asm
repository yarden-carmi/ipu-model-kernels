{# Split the two packed height rows, preserving the channel boundary. #}
{% macro emit_row(slot) %}
{% for chunk in range((in0_d3 + 127) // 128) %}
{% set start = slot * in0_d3 + chunk * 128 %}
{% set count = [128, in0_d3 - chunk * 128] | min %}
{% if in0_d3 <= 64 %}
    SET LR4 {{cr.indices_lo}} ; SET LR5 {{cr.indices_hi}} ; SET LR6 {{cr.indices_lo}} ;;
    SET LR7 {{cr.indices_hi}} ; ADDBI LRD4 {{start}} ;;
{% for i in range((count + 7) // 8) %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD4 LRD6 0 {% if not loop.first %}; ADDBI LRD4 8 ; ADDBI LRD6 8{% endif %} ;;
{% endfor %}
{% else %}
{% for i in range((count + 7) // 8) %}
{% set src = start + i * 8 %}
{% if i == 0 or src // 128 != (src - 8) // 128 %}
    SET LR1 LR9 ;;
    INC LR1 {{src // 128}} ; LD.MULT R0 LR1 {{cr.in0}} ;;
{% endif %}
    SET LR4 {{cr.indices_lo}} ; SET LR5 {{cr.indices_hi}} ; SET LR6 {{cr.indices_lo}} ;;
    SET LR7 {{cr.indices_hi}} ; ADDBI LRD4 {{src % 128}} ;;
    ADDBI LRD6 {{i * 8}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD4 LRD6 0 ;;
{% endfor %}
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {% if chunk == (in0_d3 - 1) // 128 %}{{cr.outtail}}{% else %}{{cr.full}}{% endif %}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR9 CR0 ;;
    DEC LR2 1 ; SET LR10 CR0 ;;
channel:
{% if in0_d2 >= 2 %}
    SET LR8 CR0 ;;
pair:
{% if in0_d3 <= 64 %}    LD.MULT R0 LR9 {{cr.in0}} ;; {% endif %}
{{ emit_row(0) }}
{{ emit_row(1) }}
    INC LR9 {{(2 * in0_d3 + 127) // 128}} ; INC LR8 1 ; BLT.S LR8 {{lr.pack_groups}} pair ;;
{% endif %}
{% if in0_d2 % 2 %}
{% if in0_d3 <= 64 %}    LD.MULT R0 LR9 {{cr.in0}} ;; {% endif %}
{{ emit_row(0) }}
    INC LR9 {{(2 * in0_d3 + 127) // 128}} ;;
{% endif %}
    INC LR10 1 ; BLT.S LR10 {{lr.copy_rows}} channel ;;
    HALT ;;
