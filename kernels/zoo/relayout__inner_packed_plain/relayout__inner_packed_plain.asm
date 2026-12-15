{# in0 [n, c, h, w] stored as rows (n*C + c)*G + g, lane (h%P)*W + w, P = min(H, 128//W), G = ceil(H/P).
   out0 [n, h, w, c] stored as rows ((n*H + h)*W + w)*K + k, lane c - 128k, K = ceil(C/128).
   Output positions are contiguous: position j of group g is (h, w) = (g*P + j//W, j%W), lane j. #}
{% set C = in0_d1 %}
{% set H = in0_d2 %}
{% set W = in0_d3 %}
{% set P = [H, 128 // W] | min %}
{% set G = (H + P - 1) // P %}
{% set NP = H - (G - 1) * P %}
{% set K = (C + 127) // 128 %}
{% set tl = C - 128 * (K - 1) %}
{% macro grp(label, npos) %}
    SET LR12 CR0 ; SET LR13 CR0 ;;
{% if npos > 1 %}    INC LR13 {{npos - 1}} ;;{% endif %}
{{label}}_j:
    SET LR4 LR12 ; SET LR6 LR2 ;;
{% for k in range(K) %}
{% set lim = 'LR14' if k < K - 1 else 'LR15' %}
    LD.MULT R0 LR6 {{cr.in0}} ; DEC LR5 1 ;;
{{label}}_k{{k}}:
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; LD.MULT R0 LR6 {{cr.in0}} ; INC LR6 {{G}} ; INC LR5 1 ; BLT.S LR5 {{lim}} {{label}}_k{{k}} ;;
    ACTIVATE.QUANTIZE identity {{cr.full if k < K - 1 else cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; SET LR5 CR0 ;;
{% endfor %}
    INC LR12 1 ; BLT.S LR12 LR13 {{label}}_j ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    DEC LR1 1 ; SET LR11 CR0 ;;
{% if K > 1 %}    SET LR14 CR0 ;;
    INC LR14 126 ;;{% endif %}
    SET LR15 CR0 ;;
{% if tl - 2 > 0 %}    INC LR15 {{tl - 2}} ;;{% elif tl - 2 < 0 %}    DEC LR15 1 ;;{% endif %}
{% if in0_d0 > 1 %}    INC LR11 {{in0_d0 - 1}} ;;{% endif %}
nloop:
    SET LR2 LR3 ;;
{% if G > 1 %}
    SET LR9 CR0 ; SET LR10 CR0 ;;
{% if G > 2 %}    INC LR10 {{G - 2}} ;;{% endif %}
gloop:
    {{grp('gf', P * W)}}
    INC LR2 1 ; INC LR9 1 ; BLT.S LR9 LR10 gloop ;;
{% endif %}
    {{grp('gl', NP * W)}}
{% for i in range((C * G + 254) // 255 - 1) %}    INC LR3 255 ;;
{% endfor %}    INC LR3 {{C * G - 255 * ((C * G + 254) // 255 - 1)}} ; INC LR8 1 ; BLT.S LR8 LR11 nloop ;;
    HALT ;;
