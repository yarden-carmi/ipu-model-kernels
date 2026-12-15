{% if in0_d1 == 1 and out0_d0 == 1 and out0_d2 == 1 and out0_d3 <= 128 and out0_d1 <= 16 and out0_d3 % 32 == 0 %}
{% set stride = 1 if out0_d3 == 64 else [1, in0_d2 // (out0_d1 * out0_d3)] | max %}
    SET LR5 CR0 ; SET LR1 CR0 ; SET LR12 CR0 ;;
    DEC LR1 1 ;;
{% for group in range((out0_d3 + 31) // 32) %}
{% for row in range((out0_d1 * 32 + 127) // 128) %}
{% for head in range(out0_d1) %}
{% set first = [0, (row * 128 - head + out0_d1 - 1) // out0_d1] | max %}
{% set last = [32, ((row + 1) * 128 - head + out0_d1 - 1) // out0_d1] | min %}
{% if first < last %}
{% set src = (head * out0_d3 + group * 32 + first) * stride %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
{% if src // 128 %}    INC LR0 {{ src // 128 }} ;; {% endif %}
{% if group * 32 + first %}    INC LR4 {{ group * 32 + first }} ;; {% endif %}
{% if src % 128 %}    ADDBI LRD6 {{ src % 128 }} ;; {% endif %}
{% if first * out0_d1 + head - row * 128 %}    ADDBI LRD8 {{ first * out0_d1 + head - row * 128 }} ;; {% endif %}
    SET LR5 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ; SET LR3 CR0 ;;
    LD.MULT R0 LR12 {{ cr.in1 }} ;;
    INC LR3 {{ last - first }} ;;
g_{{ group }}_{{ row }}_{{ head }}:
    MULT.RC.VE LR5 LR4 0 LR5 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 7 ; DEC LR3 1 ;;
    INC LR4 1 ; ADDBI LRD6 {{ stride }} ; ADDBI LRD8 {{ out0_d1 }} ; BGT.S LR3 CR0 g_{{ group }}_{{ row }}_{{ head }} ;;
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if row == (out0_d1 * 32 - 1) // 128 %}{{ cr.out_tail }}{% else %}{{ cr.full }}{% endif %}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endfor %}
{% endfor %}
    HALT ;;
{% else %}
{% set width = out0_d3 %}
{% set stride = [1, in0_d2 // (out0_d1 * width)] | max %}
    SET LR1 CR0 ; SET LR12 CR0 ; SET LR5 CR0 ;;
    DEC LR1 1 ;;
batch:
{% for head in range(out0_d1) %}
    SET LR13 CR0 ; SET LR14 LR12 ; SET LR2 CR0 ;;
row_{{ head }}:
    LD.MULT R0 LR13 {{ cr.in1 }} ; SET LR4 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
{% set start = head * width * stride + (1 if in0_d1 > 1 else 0) %}
{% set end = start + (width - 1) * stride %}
{% for chunk in range(start // 128, end // 128 + 1) %}
{% set first = [0, (chunk * 128 - start + stride - 1) // stride] | max %}
{% set last = [width, ((chunk + 1) * 128 - start + stride - 1) // stride] | min %}
    SET LR0 LR14 ; SET LR6 CR0 ; SET LR7 CR0 ;;
{% if chunk %}    INC LR0 {{ chunk }} ;; {% endif %}
{% if (start + first * stride) % 128 %}    ADDBI LRD6 {{ (start + first * stride) % 128 }} ;; {% endif %}
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ; SET LR3 CR0 ;;
    INC LR3 {{ last - first - 1 }} ;;
gather_{{ head }}_{{ chunk }}:
    MULT.RC.VE LR5 LR4 0 LR5 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 7 ;;
    ADDBI LRD6 {{ stride }} ; ADDBI LRD8 1 ; INC LR4 1 ;;
    DEC LR3 1 ; BGT.S LR3 CR0 gather_{{ head }}_{{ chunk }} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.out_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR13 1 ; ADD LR14 LR14 {{ cr.chunks }} ;;
    INC LR2 1 ; BLT.S LR2 {{ cr.tokens }} row_{{ head }} ;;
{% endfor %}
    HALT ;;
{% endif %}
