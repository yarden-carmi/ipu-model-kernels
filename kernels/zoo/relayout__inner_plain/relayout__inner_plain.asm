{# Pack each group of four source rows without crossing channel planes. #}
{% macro group(n) %}
{% for chunk in range((4 * in0_d3 + 127) // 128) %}
{% for slot in range(n) %}
{% set begin = [slot * in0_d3, chunk * 128] | max %}
{% set end = [(slot + 1) * in0_d3, (chunk + 1) * 128] | min %}
{% if end > begin %}
    LD.MULT R0 LR9 {{cr.in0}} ; SET LR4 {{cr.indices_lo}} ; SET LR5 {{cr.indices_hi}} ;;
    SET LR6 {{cr.indices_lo}} ; SET LR7 {{cr.indices_hi}} {% if begin != slot * in0_d3 %}; ADDBI LRD4 {{begin - slot * in0_d3}}{% endif %} ;;
{% for i in range((end - begin + 7) // 8) %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD4 LRD6 0 {% if loop.first %}; ADDBI LRD6 {{begin - chunk * 128}} ; INC LR9 1{% else %}; ADDBI LRD4 8 ; ADDBI LRD6 8{% endif %} ;;
{% endfor %}
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {% if n * in0_d3 <= chunk * 128 %}CR0{% elif n < 4 and n * in0_d3 < (chunk + 1) * 128 %}{{cr.partialtail}}{% elif 4 * in0_d3 < (chunk + 1) * 128 %}{{cr.packedtail}}{% else %}{{cr.full}}{% endif %}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR9 CR0 ;;
    DEC LR2 1 ; SET LR10 CR0 ;;
channel:
{% if in0_d2 >= 4 %}
    SET LR8 CR0 ;;
pack_loop:
{{ group(4) }}
    INC LR8 1 ; BLT.S LR8 {{lr.pack_groups}} pack_loop ;;
{% endif %}
{% if in0_d2 % 4 %}
{{ group(in0_d2 % 4) }}
{% endif %}
    INC LR10 1 ; BLT.S LR10 {{lr.copy_rows}} channel ;;
    HALT ;;
