    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; SET LR10 CR0 ;;
    {% macro group(n) %}
    SET LR6 CR0 ; SET LR7 CR0 ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0 ;;
    {% for block in range((n + 31) // 32) %}
    {% for k in range(32) %}
    {% set pos = block * 32 + k %}
    {% if pos < n %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 {% if pos > 0 %}; ADDBI LRD6 1{% endif %} ; ADD LR3 LR3 {{ cr.source_step }} {% if pos + 1 < n %}; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR0{% endif %} ;;
    {% endif %}
    {% endfor %}
    {% endfor %}
    ACTIVATE.QUANTIZE identity {{ cr.full_mask if n == 64 else cr.tail_mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ;;
    {% endmacro %}
    {% macro lane(suffix) %}
    SET LR3 LR2 ; SET LR11 CR0 ;;
    {% if 0 < in0_d1 // 64 <= 4 %}
    {% for group_index in range(in0_d1 // 64) %}
    {{ group(64) }}
    {% endfor %}
    {% elif in0_d1 // 64 %}
groups_{{ suffix }}:
    {{ group(64) }}
    INC LR11 1 ; BLT.S LR11 {{ cr.group_last }} groups_{{ suffix }} ;;
    {% endif %}
    {% if in0_d1 % 64 %}
    {{ group(in0_d1 % 64) }}
    {% endif %}
    {% endmacro %}
    {% if in0_d2 // 128 %}
chunk:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR12 CR0 ;;
lane:
    {{ lane('full') }}
    ADDBI LRD4 1 ; INC LR12 1 ; BLT.S LR12 {{ cr.lane_last }} lane ;;
    INC LR2 1 ; INC LR10 1 ; BLT.S LR10 {{ cr.chunk_last }} chunk ;;
    {% endif %}
    {% if in0_d2 % 128 %}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR12 CR0 ;;
tail_lane:
    {{ lane('tail') }}
    ADDBI LRD4 1 ; INC LR12 1 ; BLT.S LR12 {{ cr.tail_lane_last }} tail_lane ;;
    {% endif %}
    HALT ;;
