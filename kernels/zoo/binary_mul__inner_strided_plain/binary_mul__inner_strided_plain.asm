{% set pack = [out0_d1, 4] | min %}
{% macro move(srcrow, src, dst, count) %}
    SET LR3 LR1 ; SET LR8 LR4 ; SET LR9 LR5 ;;
    SET LR10 LR4 ; SET LR11 LR5 ; INC LR3 {{ srcrow }} ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.fp_hi }} 0 LR0 {{ cr.ds_pair }}.H {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 {{ 8-count }} {% if src - (8-count) %}; ADDBI LRD8 {{ src - (8-count) }}{% endif %}{% if dst - (8-count) %}; ADDBI LRD10 {{ dst - (8-count) }}{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR7 CR0 ; DEC LR2 1 ;;
row:
{% for outputrow in range((pack * out0_d3 + 127) // 128) %}
  {% for h in range(pack) %}
    {% for block in range((out0_d3 + 7) // 8) %}
      {% for source_row in range((in0_d2 + 127) // 128) %}
        {% set start = [h*out0_d3 + block*8, h*out0_d3, source_row*128, outputrow*128] | max %}
        {% set end = [h*out0_d3 + block*8 + 8, (h+1)*out0_d3, (source_row+1)*128, (outputrow+1)*128] | min %}
        {% if end > start %}{{ move(source_row, start-source_row*128, start-outputrow*128, end-start) }}{% endif %}
      {% endfor %}
    {% endfor %}
  {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if outputrow == (pack*out0_d3)//128 %}{{ cr.ds_pair }}.L{% else %}{{ cr.ds_pair }}.H{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endfor %}
    ADD LR1 LR1 {{ cr.chunks }} ; INC LR7 1 ; BLT.S LR7 {{ cr.rowsm1 }} row ;;
    HALT ;;
