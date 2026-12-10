    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR3 CR0 ;;
    {% macro scatter(start, dest, length) %}
    {% set first_count = [8, length] | min %}
    SET LR4 {{ cr.idx_lo }} ; SET LR5 {{ cr.idx_hi }} ; SET LR6 {{ cr.idx_lo }} ;;
    SET LR7 {{ cr.idx_hi }} ;;
    {% if (start - (8-first_count)) % 256 %}ADDBI LRD4 {{ (start - (8-first_count)) % 256 }} ;;{% endif %}
    {% if (dest - (8-first_count)) % 256 %}ADDBI LRD6 {{ (dest - (8-first_count)) % 256 }} ;;{% endif %}
    {% for j in range((length + 7) // 8) %}
    {% set count = [8, length - j * 8] | min %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 {{ 8-count }} ;;
    {% if not loop.last %}
    {% set next_count = [8, length - (j + 1) * 8] | min %}
    ADDBI LRD4 {{ next_count }} ; ADDBI LRD6 {{ next_count }} ;;
    {% endif %}
    {% endfor %}
    {% endmacro %}
    {% macro group(n) %}
    {% for chunk in range((in0_d3 * 2 + 127) // 128) %}
    {% for row in range(n) %}
    {% set lo = [row * in0_d3, chunk * 128] | max %}
    {% set hi = [(row + 1) * in0_d3, (chunk + 1) * 128] | min %}
    {% if hi > lo %}
    {% if row == 0 %}SET LR8 LR1 ;;{% else %}SET LR8 LR1 ;; INC LR8 1 ;;{% endif %}
    LD.MULT.CYCLIC LR8 {{ cr.in0 }} LR0 ;;
    {{ scatter(lo - row * in0_d3, lo - chunk * 128, hi - lo) }}
    {% endif %}
    {% endfor %}
    {% if n == 1 %}{% set mask = cr.single_tail if chunk == 0 else cr.zero %}{% else %}{% set mask = cr.regular_mask if loop.last else cr.active %}{% endif %}
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
    {% endfor %}
    INC LR1 {{ n }} ;;
    {% endmacro %}
plane:
    SET LR9 CR0 ;;
    {% if in0_d2 // 2 %}
pair:
    {{ group(2) }}
    INC LR9 1 ; BLT.S LR9 {{ cr.pair_count }} pair ;;
    {% endif %}
    {% if in0_d2 % 2 %}
    {{ group(1) }}
    {% endif %}
    INC LR3 1 ; BLT.S LR3 {{ cr.plane_total_new }} plane ;;
    HALT ;;
