{# Each group covers nine height positions in the packed input. #}
{% macro group(n) %}
{% set w = in0_d3 %}
{% for h in range(n) %}
    SET LR2 LR11 ; SET LR12 CR0 ;;
channel_{{ n }}_{{ h }}:
{% for chunk in range((w + 127) // 128) %}
{% set a = h * w + chunk * 128 %}
{% set b = h * w + [w, (chunk + 1) * 128]|min %}
{% for sr in range(a // 128, (b + 127) // 128) %}
{% set x = [a, sr * 128]|max %}
{% set y = [b, (sr + 1) * 128]|min %}
{% set dest = x - a %}
    SET LR3 LR2 ; SET LR4 {{ cr.idxlo }} ; SET LR5 {{ cr.idxhi }} ;;
    SET LR6 {{ cr.idxlo }} ; SET LR7 {{ cr.idxhi }} ;;
    {% if sr %}INC LR3 {{ sr }} ;;{% endif %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 {% if x % 128 %}; ADDBI LRD4 {{ x % 128 }}{% endif %}{% if dest %}; ADDBI LRD6 {{ dest }}{% endif %} ;;
{% for k in range((y - x + 7) // 8) %}
{% set cnt = [8, y - x - k * 8]|min %}
    {% if k == 0 and cnt < 8 %}ADDBI LRD4 {{ cnt - 8 }} ; ADDBI LRD6 {{ cnt - 8 }} ;;{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 {{ 8 - cnt }} {% if k %}; ADDBI LRD4 {{ cnt }} ; ADDBI LRD6 {{ cnt }}{% endif %} ;;
{% endfor %}
{% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.single_tail if chunk == (w - 1) // 128 else cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
{% endfor %}
    ADD LR2 LR2 {{ cr.plane_step }} ; INC LR12 1 ; BLT.S LR12 {{ cr.h_last }} channel_{{ n }}_{{ h }} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; DEC LR1 1 ;;
batch:
{% if in0_d2 >= 9 %}
    SET LR13 CR0 ;;
group_loop:
    {{ group(9) }}
    ADD LR11 LR11 {{ cr.tile_step }} ; INC LR13 1 ; BLT.S LR13 {{ cr.tile_limit }} group_loop ;;
{% endif %}
{% if in0_d2 % 9 %}
    {{ group(in0_d2 % 9) }}
{% endif %}
    ADD LR11 LR11 {{ cr.batch_skip_new }} ; INC LR10 1 ; BLT.S LR10 {{ cr.batch_last_new }} batch ;;
    HALT ;;
