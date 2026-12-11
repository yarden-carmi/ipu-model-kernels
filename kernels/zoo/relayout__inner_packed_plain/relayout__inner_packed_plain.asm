{# Repack directly from nine-height source groups into one/two-height rows. #}
{% set w = in0_d3 %}
{% set p = 1 %}
{% set stride = (9*w + 127)//128 %}
{% macro step(reg, amount) %}
{% for z in range(0, amount, 255) %}
    INC {{ reg }} {{ [255, amount-z] | min }} ;;
{% endfor %}
{% endmacro %}
{% macro indexes(src, dst) %}
    SET LR4 {{ cr.indices_lo }} ; SET LR5 {{ cr.indices_hi }} ; SET LR6 {{ cr.indices_lo }} ;;
    SET LR7 {{ cr.indices_hi }} ; ADDBI LRD4 {{ src }} ;;
{% endmacro %}
{% macro segment(srcrow, src, dst, n, tag) %}
    SET LR3 LR8 ;;
    {{ step('LR3', srcrow) }}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
{% set full = n // 8 %}
{% set rem = n % 8 %}
{% if full %}
    {{ indexes(src, dst) }}
    ADDBI LRD6 {{ dst }} ; MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ;;
{% if full > 1 %}
{% for i in range(full - 1) %}
    ADDBI LRD4 8 ; ADDBI LRD6 8 ; MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ;;
{% endfor %}
{% endif %}
{% endif %}
{% if rem %}
    {{ indexes(src + full*8 - (8-rem), dst + full*8 - (8-rem)) }}
    ADDBI LRD6 {{ dst + full*8 - (8-rem) }} ; MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 {{ 8-rem }} ;;
{% endif %}
{% endmacro %}
{% macro groups(start, count, prefix) %}
{% for g in range((count+p-1)//p) %}
{% set h = start + g*p %}
{% set nh = [p, count-g*p] | min %}
{% for oc in range((nh*w+127)//128) %}
{% for y in range(nh) %}
{% set sh = h+y %}
{% set first = (sh % 9)*w %}
{% for sc in range(first//128, (first+w+127)//128) %}
{% set lo = [0, sc*128-first, oc*128-y*w] | max %}
{% set hi = [w, (sc+1)*128-first, (oc+1)*128-y*w] | min %}
{% if lo < hi %}
    {{ segment((sh//9)*stride+sc, first+lo-sc*128, y*w+lo-oc*128, hi-lo, prefix ~ '_' ~ g ~ '_' ~ oc ~ '_' ~ y ~ '_' ~ sc) }}
{% endif %}
{% endfor %}
{% endfor %}
    INC LR2 1 ; ACTIVATE.QUANTIZE identity {{ cr.tail_ds if (g == (count+p-1)//p-1 and nh < p) else cr.full_ds ~ '.H' }}{{ '.L' if (g == (count+p-1)//p-1 and nh < p) else '' }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
{% endfor %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; DEC LR2 1 ;;
    SET LR11 {{ cr.planes }} ;;
plane:
    SET LR8 LR1 ;;
{% if in0_d2 >= 18 %}
    SET LR9 CR0 ;;
    INC LR9 {{ in0_d2 // 18 }} ;;
block:
    {{ groups(0, 18, 'block') }}
    ADD LR8 LR8 {{ cr.block_stride }} ; DEC LR9 1 ; BNE LR9 CR1 block ;;
{% endif %}
{% if in0_d2 % 18 %}
    {{ groups(0, in0_d2 % 18, 'last') }}
{% endif %}
    ADD LR1 LR1 {{ cr.plane_stride }} ; DEC LR11 1 ; BNE LR11 CR1 plane ;;
    HALT ;;
