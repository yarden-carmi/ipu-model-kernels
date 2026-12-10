    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR10 CR0 ;;
    {% macro pair(n) %}
    {% if n == 2 and in0_d3 <= 64 %}
    SET LR3 LR12 ; SET LR6 CR0 ; SET LR7 {{ cr.offset_second }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    {% for block in range((in0_d3 + 31) // 32) %}
    {% for k in range(32) %}
    {% set pos = block * 32 + k %}
    {% if pos < in0_d3 %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 6 {% if pos > 0 %}; ADDBI LRD6 1{% endif %} {% if pos + 1 < in0_d3 %}; ADD LR3 LR3 {{ cr.source_step }} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0{% endif %} ;;
    {% endif %}
    {% endfor %}
    {% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.regular_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% else %}
    {% for chunk in range((2 * in0_d3 + 127) // 128) %}
    {% set start = chunk * 128 %}
    {% set end = [start + 128, n * in0_d3] | min %}
    {% if end > start %}
    SET LR3 LR12 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    {% if start >= in0_d3 %}ADD LR3 LR3 {{ cr.offset_second }} ; ADDBI LRD4 1 ;;{% endif %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    {% for block in range((end - start + 31) // 32) %}
    {% for k in range(32) %}
    {% set pos = start + block * 32 + k %}
    {% if pos < end %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 {% if pos > start %}; ADDBI LRD6 1{% endif %} {% if pos == in0_d3 %}; ADDBI LRD4 1{% endif %} {% if pos + 1 < end %}{% if pos + 1 == in0_d3 %}; SET LR3 LR12{% else %}; ADD LR3 LR3 {{ cr.source_step }}{% endif %} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0{% endif %} ;;
    {% endif %}
    {% endfor %}
    {% endfor %}
    {% if n == 1 %}{% set mask = cr.single_tail %}{% elif loop.last %}{% set mask = cr.regular_mask %}{% else %}{% set mask = cr.active %}{% endif %}
    ACTIVATE.QUANTIZE identity {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% if start >= in0_d3 or end > in0_d3 %}ADDBI LRD4 255 ;;{% endif %}
    {% else %}
    ACTIVATE.QUANTIZE identity CR0.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% endif %}
    {% endfor %}
    {% endif %}
    {% endmacro %}
plane:
    SET LR12 LR2 ; SET LR11 CR0 ;;
    {% if in0_d2 // 128 %}
full_chunk:
    SET LR4 CR0 ; {% if in0_d3 <= 64 %}SET LR5 {{ cr.source_indices }}{% else %}SET LR5 CR0{% endif %} ; SET LR13 CR0 ;;
full_pair:
    {{ pair(2) }}
    ADDBI LRD4 2 ; INC LR13 1 ; BLT.S LR13 {{ cr.limits }}.L full_pair ;;
    INC LR12 1 ; INC LR11 1 ; BLT.S LR11 {{ cr.limits }}.H full_chunk ;;
    {% endif %}
    {% if in0_d2 % 128 %}
    SET LR4 CR0 ; {% if in0_d3 <= 64 %}SET LR5 {{ cr.source_indices }}{% else %}SET LR5 CR0{% endif %} ; SET LR13 CR0 ;;
    {% if (in0_d2 % 128) // 2 %}
tail_pair:
    {{ pair(2) }}
    ADDBI LRD4 2 ; INC LR13 1 ; BLT.S LR13 {{ cr.tail_pairs }} tail_pair ;;
    {% endif %}
    {% if in0_d2 % 2 %}
    {% if in0_d3 <= 64 %}SET LR5 LR4 ;;{% endif %}
    {{ pair(1) }}
    {% endif %}
    {% endif %}
    ADD LR2 LR2 {{ cr.source_plane }} ; INC LR10 1 ; BLT.S LR10 {{ cr.plane_total_new }} plane ;;
    HALT ;;
