{# Pack nine rows, followed by four zero padding rows. #}
{% if in0_d3 == 128 %}
{% macro direct_group(n) %}
{% for i in range(n) %}
    INC LR9 1 ; LD.MULT R0 LR9 {{cr.in0}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endfor %}
{% for i in range(13-n) %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} CR0.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR9 CR0 ;;
    DEC LR2 1 ; DEC LR9 1 ; SET LR10 CR0 ;;
channel:
{% if in0_d2 >= 9 %}
    SET LR8 CR0 ;;
pack_loop:
{{ direct_group(9) }}
    INC LR8 1 ; BLT.S LR8 {{lr.pack_groups}} pack_loop ;;
{% endif %}
{% if in0_d2 % 9 %}
{{ direct_group(in0_d2 % 9) }}
{% endif %}
    INC LR10 1 ; BLT.S LR10 {{lr.copy_rows}} channel ;;
    HALT ;;
{% else %}
{% macro group(n) %}
{% for chunk in range((9 * in0_d3 + 127) // 128) %}
{% for slot in range(n) %}
{% set begin = [slot * in0_d3, chunk * 128] | max %}
{% set end = [(slot + 1) * in0_d3, (chunk + 1) * 128] | min %}
{% if end > begin %}
    SET LR1 LR9 ;;
    INC LR1 {{slot * ((in0_d3 + 127) // 128) + (begin - slot * in0_d3) // 128}} ; LD.MULT R0 LR1 {{cr.in0}} ;;
{% if begin == chunk * 128 and end - begin == 128 and (begin - slot * in0_d3) % 128 == 0 %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
{% else %}
    SET LR4 {{cr.indices_lo}} ; SET LR5 {{cr.indices_hi}} ; SET LR6 {{cr.indices_lo}} ;;
    SET LR7 {{cr.indices_hi}} ; ADDBI LRD4 {{(begin - slot * in0_d3) % 128}} ;;
    ADDBI LRD6 {{begin - chunk * 128}} ;;
{% for i in range((end - begin + 7) // 8) %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD4 LRD6 0 {% if not loop.first %}; ADDBI LRD4 8 ; ADDBI LRD6 8{% endif %} ;;
{% endfor %}
{% endif %}
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {% if n * in0_d3 <= chunk * 128 %}CR0{% elif n < 9 and n * in0_d3 < (chunk + 1) * 128 %}{{cr.partialtail}}{% elif 9 * in0_d3 < (chunk + 1) * 128 %}{{cr.packedtail}}{% else %}{{cr.full}}{% endif %}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endfor %}
{% for i in range(4) %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} CR0.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endfor %}
    INC LR9 {{n * ((in0_d3 + 127) // 128)}} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR9 CR0 ;;
    DEC LR2 1 ; SET LR10 CR0 ;;
channel:
{% if in0_d2 >= 9 %}
    SET LR8 CR0 ;;
pack_loop:
{{ group(9) }}
    INC LR8 1 ; BLT.S LR8 {{lr.pack_groups}} pack_loop ;;
{% endif %}
{% if in0_d2 % 9 %}
{{ group(in0_d2 % 9) }}
{% endif %}
    INC LR10 1 ; BLT.S LR10 {{lr.copy_rows}} channel ;;
    HALT ;;
{% endif %}
