{% set C = in0_d2 %}
{% set step = [128, 4 * out0_d1] | min %}
{% set gcd = 128 if C % 128 == 0 and step == 128 else 64 if C % 64 == 0 else 32 if C % 32 == 0 else 16 if C % 16 == 0 else 8 %}
{% set phases = C // gcd %}
// The input view is a linear traversal of in0. Gather consecutive groups
// of eight into the packed output order, skipping the padding of each row.
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR2 {{ cr.seq_lo }} ; SET LR3 {{ cr.seq_hi }} ;;
    B phase_0 ;;
{% for p in range(phases) %}
phase_{{ p }}:
    SET LR4 {{ cr.seq_lo }} ; SET LR5 {{ cr.seq_hi }} ;;
{% for j in range(step // 8) %}
    {% set pos = (p * step + j * 8) % C %}
    {% if j == 0 %}
    SET LR2 {{ cr.seq_lo }} ; SET LR3 {{ cr.seq_hi }} ;;
    {% if pos % 128 %}ADDBI LRD2 {{ pos % 128 }} ;;{% endif %}
    {% elif pos == 0 or pos == 128 %}
    SET LR2 {{ cr.seq_lo }} ; SET LR3 {{ cr.seq_hi }} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    {% endif %}
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD2 LRD4 0 ; {% if j > 0 %}ADDBI LRD4 8 ; {% if pos != 0 and pos != 128 %}ADDBI LRD2 8 ;{% endif %}{% endif %} ;;
{% endfor %}
    LD.MULT R0 LR9 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.outmask }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outmask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR10 ;;
    BEQ LR10 {{ cr.lastrow }} finish ; INC LR10 1 ; INC LR9 {{ 2 if out0_d1 == 16 else 1 }} ;;
    {% set end = ((p + 1) * step) % C %}
    {% if end == 0 or end == 128 %}INC LR1 1 ;{% endif %} LD.MULT R0 LR1 {{ cr.in0 }} ; B phase_{{ (p + 1) % phases }} ;;
{% endfor %}
finish:
    HALT ;;
