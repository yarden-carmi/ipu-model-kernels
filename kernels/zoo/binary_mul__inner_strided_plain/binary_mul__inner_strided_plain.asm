{% set width = out0_d3 %}
{% set stride = [1, in0_d2 // (out0_d1 * width)] | max %}
{% set pack = [1, 128 // out0_d1] | max %}
    SET LR1 CR0 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    SET LR12 CR0 ; SET LR5 CR0 ; DEC LR1 1 ;;
token:
    LD.MULT R0 LR11 {{ cr.in1 }} ;;
{% for group in range((width + pack - 1) // pack) %}
{% set x0 = group * pack %}
{% set x1 = [width, x0 + pack] | min %}
{% for head in range(out0_d1) %}
{% set start = head * width * stride + (1 if in0_d1 > 1 else 0) %}
{% set firstchunk = (start + x0 * stride) // 128 %}
{% set lastchunk = (start + (x1 - 1) * stride) // 128 %}
{% for chunk in range(firstchunk, lastchunk + 1) %}
{% set first = [x0, (chunk * 128 - start + stride - 1) // stride] | max %}
{% set last = [x1, ((chunk + 1) * 128 - start + stride - 1) // stride] | min %}
    SET LR2 LR10 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR4 CR0 ;;
{% if chunk %}    INC LR2 {{ chunk }} ;; {% endif %}
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR5 ; SET LR3 CR0{% if (start + first * stride) % 128 %} ; ADDBI LRD6 {{ (start + first * stride) % 128 }}{% endif %}{% if (first - x0) * out0_d1 + head %} ; ADDBI LRD8 {{ (first - x0) * out0_d1 + head }}{% endif %} ;;
{% if first %}    INC LR4 {{ first }} ;; {% endif %}
{% if last - first > 1 %}
    INC LR3 {{ last - first - 1 }} ;;
gather_{{ group }}_{{ head }}_{{ chunk }}:
    MULT.RC.VE LR5 LR4 0 LR5 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 7 ;;
    ADDBI LRD6 {{ stride }} ; ADDBI LRD8 {{ out0_d1 }} ; INC LR4 1 ;;
    DEC LR3 1 ; BGT.S LR3 CR0 gather_{{ group }}_{{ head }}_{{ chunk }} ;;
{% else %}
    MULT.RC.VE LR5 LR4 0 LR5 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 7 ;;
{% endif %}
{% endfor %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if loop.last %}{{ cr.out_tail }}{% else %}{{ cr.full }}{% endif %}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endfor %}
    ADD LR10 LR10 {{ cr.chunks }} ; INC LR11 1 ; INC LR12 1 ; BLT.S LR12 {{ cr.tokens }} token ;;
    HALT ;;
