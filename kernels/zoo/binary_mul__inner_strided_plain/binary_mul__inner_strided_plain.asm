{% set pack = [out0_d3, 128] | min %}
{% set stride = 1 if out0_d3 == 64 else [1, in0_d2 // (out0_d1 * out0_d3)] | max %}
    SET LR1 CR0 ; SET LR5 CR0 ;;
    DEC LR1 1 ;;
{% for head in range(out0_d1) %}
{% for group in range((out0_d3 + pack - 1) // pack) %}
{% set start = (head * out0_d3 + group * pack) * stride %}
{% set count = [pack, out0_d3 - group * pack] | min %}
{% set end = start + (count - 1) * stride %}
    SET LR12 CR0 ;;
{% if group %}    INC LR12 {{ group }} ;;
{% endif %}
{% for chunk in range(start // 128, end // 128 + 1) %}
{% set first = [0, (chunk * 128 - start + stride - 1) // stride] | max %}
{% set last = [count, ((chunk + 1) * 128 - start + stride - 1) // stride] | min %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    {% if chunk %}INC LR0 {{ chunk }} ; {% endif %}{% if first %}INC LR4 {{ first }} ; {% endif %}{% if (start + first * stride) % 128 %}ADDBI LRD6 {{ (start + first * stride) % 128 }} ; {% endif %}{% if chunk or first or (start + first * stride) % 128 %};;{% endif %}
{% if first %}    ADDBI LRD8 {{ first }} ;; {% endif %}
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ; SET LR3 CR0 ;;
    LD.MULT R0 LR12 {{ cr.in1 }} ; INC LR3 {{ last - first }} ;;
g_{{ head }}_{{ group }}_{{ chunk }}:
    MULT.RC.VE LR5 LR4 0 LR5 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 7 ; DEC LR3 1 ;;
    INC LR4 1 ; ADDBI LRD6 {{ stride }} ; ADDBI LRD8 1 ; BGT.S LR3 CR0 g_{{ head }}_{{ group }}_{{ chunk }} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {% if group == (out0_d3 - 1) // pack %}{{ cr.pack_tail }}{% else %}{{ cr.pack_full }}{% endif %}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endfor %}
{% endfor %}
    HALT ;;
