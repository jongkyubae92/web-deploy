FROM nginx:stable-alpine
COPY server/default.conf /etc/nginx/conf.d/default.conf
COPY site/ /var/www/site/
RUN chmod -R a+rX /var/www/site
